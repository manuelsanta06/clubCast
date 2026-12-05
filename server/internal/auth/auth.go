package auth

import(
	"context"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"fmt"
	"log/slog"
	"math/big"
	"net/mail"
	"strings"
	"time"
	"unicode"
	"unicode/utf8"

	"github.com/alexedwards/argon2id"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

const VerificationTTL=10*time.Minute
const ResendDelay=time.Minute
const SessionTTL=30*24*time.Hour

var passwordParams=&argon2id.Params{Memory:19*1024,Iterations:2,Parallelism:1,SaltLength:16,KeyLength:32}

type Mailer interface{
	SendVerification(context.Context,string,string,int)error
}

type Service struct{
	pool *pgxpool.Pool
	mailer Mailer
	secret []byte
	logger *slog.Logger
	hashSlots chan struct{}
	dummyHash string
}

type User struct{
	ID string `json:"id"`
	AuthMethod string `json:"auth_method"`
	Email string `json:"email"`
	DisplayName string `json:"display_name"`
	EmailVerified bool `json:"email_verified"`
	EmailVerifiedAt *time.Time `json:"email_verified_at"`
	IsSuperadmin bool `json:"is_superadmin"`
	CreatedAt time.Time `json:"created_at"`
	UpdatedAt time.Time `json:"updated_at"`
	LastLoginAt *time.Time `json:"last_login_at"`
	passwordHash *string
	disabledAt *time.Time
}

type Verification struct{
	ID string `json:"id"`
	ExpiresIn int `json:"expires_in"`
	ResendAfter int `json:"resend_after"`
}

type Login struct{
	User User `json:"user"`
	Token string `json:"token,omitempty"`
	ExpiresAt time.Time `json:"expires_at"`
}

type Session struct{
	ID string
	User User
	ExpiresAt time.Time
}

type Error struct{
	Code string
	RetryAfter int
}

func(e *Error) Error()string{return e.Code}
func failure(code string)*Error{return &Error{Code:code}}

func New(ctx context.Context,pool *pgxpool.Pool,mailer Mailer,secret []byte,logger *slog.Logger)(*Service,error){
	if len(secret)<32{return nil,fmt.Errorf("verification secret must contain at least 32 bytes")}
	var migrated bool
	if err:=pool.QueryRow(ctx,"SELECT to_regclass('public.email_verifications') IS NOT NULL").Scan(&migrated);err!=nil{return nil,err}
	if !migrated{return nil,fmt.Errorf("database migrations are missing; run go run ./cmd/migrate up")}
	dummy,err:=randomToken()
	if err!=nil{return nil,err}
	hash,err:=argon2id.CreateHash(dummy,passwordParams)
	if err!=nil{return nil,err}
	return &Service{pool:pool,mailer:mailer,secret:secret,logger:logger,hashSlots:make(chan struct{},4),dummyHash:hash},nil
}

func NormalizeEmail(value string)(string,error){
	value=strings.TrimSpace(value)
	parsed,err:=mail.ParseAddress(value)
	if err!=nil || parsed.Address!=value || len(value)>254 || strings.ContainsAny(value,"\r\n"){
		return "",failure("invalid_email")
	}
	return strings.ToLower(value),nil
}

func validateName(name string)error{
	if utf8.RuneCountInString(name)<1 || utf8.RuneCountInString(name)>100{return failure("invalid_display_name")}
	for _,char:=range name{if unicode.IsControl(char){return failure("invalid_display_name")}}
	return nil
}

func validatePassword(password string)error{
	length:=utf8.RuneCountInString(password)
	if length<15 || length>128{return failure("invalid_password")}
	return nil
}

func randomToken()(string,error){
	buffer:=make([]byte,32)
	if _,err:=rand.Read(buffer);err!=nil{return "",err}
	return base64.RawURLEncoding.EncodeToString(buffer),nil
}

func verificationCode()(string,error){
	value,err:=rand.Int(rand.Reader,big.NewInt(1000000))
	if err!=nil{return "",err}
	return fmt.Sprintf("%06d",value.Int64()),nil
}

func(s *Service) digest(purpose string,value string)[]byte{
	hash:=hmac.New(sha256.New,s.secret)
	hash.Write([]byte(purpose+"\x00"+value))
	return hash.Sum(nil)
}

func validToken(token string)bool{
	if len(token)!=43{return false}
	decoded,err:=base64.RawURLEncoding.DecodeString(token)
	return err==nil && len(decoded)==32
}

func(s *Service) hashPassword(ctx context.Context,password string)(string,error){
	select{case s.hashSlots<-struct{}{}:case <-ctx.Done():return "",ctx.Err()}
	defer func(){<-s.hashSlots}()
	return argon2id.CreateHash(password,passwordParams)
}

func(s *Service) checkPassword(ctx context.Context,password string,hash string)(bool,error){
	select{case s.hashSlots<-struct{}{}:case <-ctx.Done():return false,ctx.Err()}
	defer func(){<-s.hashSlots}()
	return argon2id.ComparePasswordAndHash(password,hash)
}

const userColumns="id::text,auth_method,email,display_name,email_verified_at,is_superadmin,created_at,updated_at,last_login_at,password_hash,disabled_at"

func scanUser(row pgx.Row)(User,error){
	var user User
	err:=row.Scan(&user.ID,&user.AuthMethod,&user.Email,&user.DisplayName,&user.EmailVerifiedAt,
		&user.IsSuperadmin,&user.CreatedAt,&user.UpdatedAt,&user.LastLoginAt,&user.passwordHash,&user.disabledAt)
	user.EmailVerified=user.EmailVerifiedAt!=nil
	return user,err
}

func rollback(tx pgx.Tx){
	ctx,cancel:=context.WithTimeout(context.Background(),3*time.Second)
	defer cancel()
	tx.Rollback(ctx)
}

type queryer interface{
	QueryRow(context.Context,string,...any)pgx.Row
}

func(s *Service) limit(ctx context.Context,key string,maximum int,window time.Duration)error{
	return s.takeLimit(ctx,s.pool,key,maximum,window)
}

func(s *Service) takeLimit(ctx context.Context,query queryer,key string,maximum int,window time.Duration)error{
	var allowed bool
	var expires time.Time
	err:=query.QueryRow(ctx,`INSERT INTO auth_rate_limits(key_hash,attempts,expires_at)
		VALUES($1,1,now()+$3::integer*interval '1 second')
		ON CONFLICT(key_hash) DO UPDATE SET
		attempts=CASE WHEN auth_rate_limits.expires_at<=now() THEN 1 ELSE least(auth_rate_limits.attempts+1,$2+1) END,
		expires_at=CASE WHEN auth_rate_limits.expires_at<=now() THEN EXCLUDED.expires_at ELSE auth_rate_limits.expires_at END
		RETURNING attempts<=$2,expires_at`,s.digest("rate",key),maximum,int(window.Seconds())).Scan(&allowed,&expires)
	if err!=nil{return err}
	if !allowed{
		retry:=max(1,int(time.Until(expires).Seconds())+1)
		return &Error{Code:"rate_limited",RetryAfter:retry}
	}
	return nil
}

func(s *Service) Limit(ctx context.Context,operation string,ip string)error{
	maximum:=30
	if operation=="register"{maximum=10}
	return s.limit(ctx,"ip:"+operation+":"+ip,maximum,15*time.Minute)
}

func(s *Service) Cleanup(ctx context.Context){
	for _,table:=range []string{"sessions","email_verifications","auth_rate_limits"}{
		if _,err:=s.pool.Exec(ctx,"DELETE FROM "+table+" WHERE expires_at<now()");err!=nil{
			if ctx.Err()==nil{s.logger.Error("expired authentication data cleanup failed")}
			return
		}
	}
}
