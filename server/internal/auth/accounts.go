package auth

import(
	"context"
	"crypto/sha256"
	"errors"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
)

func(s *Service) Register(ctx context.Context,email string,password string,name string)(Verification,error){
	email,err:=NormalizeEmail(email)
	if err!=nil{return Verification{},err}
	name=strings.TrimSpace(name)
	if err:=validateName(name);err!=nil{return Verification{},err}
	if err:=validatePassword(password);err!=nil{return Verification{},err}
	if err:=s.limit(ctx,"register:"+email,5,time.Hour);err!=nil{return Verification{},err}
	hash,err:=s.hashPassword(ctx,password)
	if err!=nil{return Verification{},err}
	tx,err:=s.pool.Begin(ctx)
	if err!=nil{return Verification{},err}
	defer rollback(tx)
	user,err:=scanUser(tx.QueryRow(ctx,`INSERT INTO users(auth_method,email,display_name,password_hash)
		VALUES('password',$1,$2,$3) ON CONFLICT(email) WHERE auth_method='password' DO NOTHING RETURNING `+userColumns,email,name,hash))
	if errors.Is(err,pgx.ErrNoRows){
		user,err=scanUser(tx.QueryRow(ctx,"SELECT "+userColumns+" FROM users WHERE auth_method='password' AND email=$1 FOR UPDATE",email))
	}
	if err!=nil{return Verification{},err}
	verification,code,err:=s.newVerification(ctx,tx,user.ID,hash,name)
	if err!=nil{return Verification{},err}
	if err:=tx.Commit(ctx);err!=nil{return Verification{},err}
	// Existing verified/disabled accounts get an inert challenge with the same
	// cooldown and attempt behavior, but no email or credential changes.
	if !user.EmailVerified && user.disabledAt==nil{s.deliver(ctx,email,code)}
	return verification,nil
}

func(s *Service) Login(ctx context.Context,email string,password string,client string)(Login,error){
	email,err:=NormalizeEmail(email)
	if err!=nil{return Login{},failure("invalid_credentials")}
	if err:=s.limit(ctx,"login:"+email,10,15*time.Minute);err!=nil{return Login{},err}
	if len(password)>512 || password==""{return Login{},failure("invalid_credentials")}
	user,err:=scanUser(s.pool.QueryRow(ctx,"SELECT "+userColumns+" FROM users WHERE auth_method='password' AND email=$1",email))
	if err!=nil && !errors.Is(err,pgx.ErrNoRows){return Login{},err}
	hash:=s.dummyHash
	if user.passwordHash!=nil{hash=*user.passwordHash}
	match,err:=s.checkPassword(ctx,password,hash)
	if err!=nil{return Login{},err}
	if !match || user.ID=="" || user.disabledAt!=nil{return Login{},failure("invalid_credentials")}
	tx,err:=s.pool.Begin(ctx)
	if err!=nil{return Login{},err}
	defer rollback(tx)
	current,err:=scanUser(tx.QueryRow(ctx,"SELECT "+userColumns+" FROM users WHERE id=$1 FOR UPDATE",user.ID))
	if err!=nil{return Login{},err}
	// Verification can change credentials while Argon2 is running.
	if current.disabledAt!=nil || current.passwordHash==nil || *current.passwordHash!=hash{
		return Login{},failure("invalid_credentials")
	}
	result,err:=s.createSession(ctx,tx,current,client)
	if err!=nil{return Login{},err}
	if err:=tx.Commit(ctx);err!=nil{return Login{},err}
	return result,nil
}

func(s *Service) createSession(ctx context.Context,tx pgx.Tx,user User,client string)(Login,error){
	client=strings.TrimSpace(client)
	if len([]rune(client))>100{return Login{},failure("invalid_client_name")}
	token,err:=randomToken()
	if err!=nil{return Login{},err}
	digest:=sha256.Sum256([]byte(token))
	var expires time.Time
	if err:=tx.QueryRow(ctx,`INSERT INTO sessions(user_id,token_hash,client_name,expires_at)
		VALUES($1,$2,$3,now()+$4::integer*interval '1 second') RETURNING expires_at`,
		user.ID,digest[:],client,int(SessionTTL.Seconds())).Scan(&expires);err!=nil{return Login{},err}
	if _,err:=tx.Exec(ctx,"UPDATE users SET last_login_at=now() WHERE id=$1",user.ID);err!=nil{return Login{},err}
	user,err=scanUser(tx.QueryRow(ctx,"SELECT "+userColumns+" FROM users WHERE id=$1",user.ID))
	return Login{User:user,Token:token,ExpiresAt:expires},err
}

func(s *Service) Authenticate(ctx context.Context,token string)(Session,error){
	if !validToken(token){return Session{},failure("unauthorized")}
	digest:=sha256.Sum256([]byte(token))
	var session Session
	user:=&session.User
	// Read session validity and privileges from the same database snapshot.
	err:=s.pool.QueryRow(ctx,`SELECT s.id::text,s.expires_at,u.id::text,u.auth_method,u.email,u.display_name,
		u.email_verified_at,u.is_superadmin,u.created_at,u.updated_at,u.last_login_at FROM sessions s
		JOIN users u ON u.id=s.user_id WHERE s.token_hash=$1 AND s.revoked_at IS NULL
		AND s.expires_at>now() AND u.disabled_at IS NULL`,digest[:]).Scan(
		&session.ID,&session.ExpiresAt,&user.ID,&user.AuthMethod,&user.Email,&user.DisplayName,
		&user.EmailVerifiedAt,&user.IsSuperadmin,&user.CreatedAt,&user.UpdatedAt,&user.LastLoginAt)
	if errors.Is(err,pgx.ErrNoRows){return Session{},failure("unauthorized")}
	user.EmailVerified=user.EmailVerifiedAt!=nil
	return session,err
}

func(s *Service) Logout(ctx context.Context,token string)error{
	if !validToken(token){return nil}
	digest:=sha256.Sum256([]byte(token))
	_,err:=s.pool.Exec(ctx,"UPDATE sessions SET revoked_at=now() WHERE token_hash=$1 AND revoked_at IS NULL",digest[:])
	return err
}
