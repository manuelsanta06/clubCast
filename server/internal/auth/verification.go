package auth

import(
	"context"
	"crypto/subtle"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
)

func(s *Service) newVerification(ctx context.Context,tx pgx.Tx,userID string,hash string,name string)(Verification,string,error){
	id,err:=randomToken()
	if err!=nil{return Verification{},"",err}
	code,err:=verificationCode()
	if err!=nil{return Verification{},"",err}
	_,err=tx.Exec(ctx,`INSERT INTO email_verifications(id,user_id,code_hash,pending_password_hash,pending_display_name,expires_at)
		VALUES($1,$2,$3,$4,$5,now()+$6::integer*interval '1 second')`,
		id,userID,s.digest("verification",id+"\x00"+code),hash,name,int(VerificationTTL.Seconds()))
	return Verification{ID:id,ExpiresIn:int(VerificationTTL.Seconds()),ResendAfter:int(ResendDelay.Seconds())},code,err
}

func(s *Service) deliver(ctx context.Context,email string,code string){
	if err:=s.mailer.SendVerification(ctx,email,code,int(VerificationTTL/time.Minute));err!=nil{
		// Accepted requests remain recoverable through resend, without leaking
		// recipient addresses, passwords, SMTP credentials or verification codes.
		s.logger.Error("verification email delivery failed")
	}
}

// RequestVerification supports accounts that logged in before verifying email.
func(s *Service) RequestVerification(ctx context.Context,session Session)(Verification,error){
	if session.User.EmailVerified{return Verification{},failure("email_already_verified")}
	if err:=s.limit(ctx,"verification:"+session.User.Email,5,time.Hour);err!=nil{return Verification{},err}
	tx,err:=s.pool.Begin(ctx)
	if err!=nil{return Verification{},err}
	defer rollback(tx)
	user,err:=scanUser(tx.QueryRow(ctx,"SELECT "+userColumns+" FROM users WHERE id=$1 FOR UPDATE",session.User.ID))
	if err!=nil{return Verification{},err}
	if user.EmailVerified || user.disabledAt!=nil || user.passwordHash==nil{return Verification{},failure("verification_invalid")}
	verification,code,err:=s.newVerification(ctx,tx,user.ID,*user.passwordHash,user.DisplayName)
	if err!=nil{return Verification{},err}
	if err:=tx.Commit(ctx);err!=nil{return Verification{},err}
	s.deliver(ctx,user.Email,code)
	return verification,nil
}

func(s *Service) Verify(ctx context.Context,id string,code string,client string)(Login,error){
	if !validToken(id) || len(code)!=6{return Login{},failure("verification_invalid")}
	for _,char:=range code{if char<'0' || char>'9'{return Login{},failure("verification_invalid")}}
	var userID string
	err:=s.pool.QueryRow(ctx,"SELECT user_id::text FROM email_verifications WHERE id=$1",id).Scan(&userID)
	if errors.Is(err,pgx.ErrNoRows){return Login{},failure("verification_invalid")}
	if err!=nil{return Login{},err}
	tx,err:=s.pool.Begin(ctx)
	if err!=nil{return Login{},err}
	defer rollback(tx)
	// Lock user first in every verification operation to keep a consistent order.
	user,err:=scanUser(tx.QueryRow(ctx,"SELECT "+userColumns+" FROM users WHERE id=$1 FOR UPDATE",userID))
	if err!=nil{return Login{},err}
	var hash []byte
	var pendingPassword,pendingName string
	var attempts int
	var active bool
	err=tx.QueryRow(ctx,`SELECT code_hash,pending_password_hash,pending_display_name,attempts,expires_at>now()
		FROM email_verifications WHERE id=$1 AND user_id=$2 FOR UPDATE`,id,userID).
		Scan(&hash,&pendingPassword,&pendingName,&attempts,&active)
	if errors.Is(err,pgx.ErrNoRows){return Login{},failure("verification_invalid")}
	if err!=nil{return Login{},err}
	if !active{return Login{},failure("verification_expired")}
	if attempts>=5{return Login{},failure("verification_attempts_exhausted")}
	if _,err:=tx.Exec(ctx,"UPDATE email_verifications SET attempts=attempts+1 WHERE id=$1",id);err!=nil{return Login{},err}
	if subtle.ConstantTimeCompare(hash,s.digest("verification",id+"\x00"+code))!=1 || user.EmailVerified || user.disabledAt!=nil{
		// Failed guesses must commit their attempt count instead of rolling back.
		if err:=tx.Commit(ctx);err!=nil{return Login{},err}
		return Login{},failure("verification_invalid")
	}
	// Bind the accepted password to this registration challenge. A later signup
	// for the same unverified email cannot substitute its own password.
	_,err=tx.Exec(ctx,`UPDATE users SET password_hash=$2,display_name=$3,email_verified_at=now(),updated_at=now()
		WHERE id=$1`,userID,pendingPassword,pendingName)
	if err!=nil{return Login{},err}
	if _,err:=tx.Exec(ctx,"UPDATE sessions SET revoked_at=now() WHERE user_id=$1 AND revoked_at IS NULL",userID);err!=nil{return Login{},err}
	if _,err:=tx.Exec(ctx,"DELETE FROM email_verifications WHERE user_id=$1",userID);err!=nil{return Login{},err}
	user,err=scanUser(tx.QueryRow(ctx,"SELECT "+userColumns+" FROM users WHERE id=$1",userID))
	if err!=nil{return Login{},err}
	result,err:=s.createSession(ctx,tx,user,client)
	if err!=nil{return Login{},err}
	if err:=tx.Commit(ctx);err!=nil{return Login{},err}
	return result,nil
}

func(s *Service) Resend(ctx context.Context,id string)error{
	if !validToken(id){return nil}
	var userID string
	err:=s.pool.QueryRow(ctx,"SELECT user_id::text FROM email_verifications WHERE id=$1",id).Scan(&userID)
	if errors.Is(err,pgx.ErrNoRows){return nil}
	if err!=nil{return err}
	tx,err:=s.pool.Begin(ctx)
	if err!=nil{return err}
	defer rollback(tx)
	user,err:=scanUser(tx.QueryRow(ctx,"SELECT "+userColumns+" FROM users WHERE id=$1 FOR UPDATE",userID))
	if err!=nil{return err}
	var active,cooledDown bool
	var attempts int
	var oldHash []byte
	err=tx.QueryRow(ctx,`SELECT expires_at>now(),last_sent_at<=now()-$3::integer*interval '1 second',attempts,code_hash
		FROM email_verifications WHERE id=$1 AND user_id=$2 FOR UPDATE`,id,userID,int(ResendDelay.Seconds())).Scan(&active,&cooledDown,&attempts,&oldHash)
	if errors.Is(err,pgx.ErrNoRows){return nil}
	if err!=nil{return err}
	if !active{return failure("verification_expired")}
	if attempts>=5{return failure("verification_attempts_exhausted")}
	if !cooledDown{return &Error{Code:"rate_limited",RetryAfter:int(ResendDelay.Seconds())}}
	if err:=s.takeLimit(ctx,tx,"resend:"+user.Email,5,time.Hour);err!=nil{return err}
	var code string
	var newHash []byte
	for{
		code,err=verificationCode()
		if err!=nil{return err}
		newHash=s.digest("verification",id+"\x00"+code)
		if subtle.ConstantTimeCompare(oldHash,newHash)!=1{break}
	}
	// Resending preserves the original deadline and consumed attempts.
	if _,err:=tx.Exec(ctx,"UPDATE email_verifications SET code_hash=$2,last_sent_at=now() WHERE id=$1",id,newHash);err!=nil{return err}
	if err:=tx.Commit(ctx);err!=nil{return err}
	if !user.EmailVerified && user.disabledAt==nil{s.deliver(ctx,user.Email,code)}
	return nil
}
