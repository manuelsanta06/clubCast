package admin

import(
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/manuelsanta06/clubCast/server/internal/auth"
)

// Resolve identifies an exact account. Email lookup requires an explicit method
// and rejects ambiguous Google identities rather than selecting one arbitrarily.
func Resolve(ctx context.Context,pool *pgxpool.Pool,id string,email string,method string)(string,error){
	if id!=""{
		var parsed pgtype.UUID
		if email!="" || method!="" || len(id)!=36 || parsed.Scan(id)!=nil{
			return "",fmt.Errorf("supply either a valid user ID or an email with its authentication method")
		}
		return id,nil
	}
	if method!="password" && method!="google"{return "",fmt.Errorf("email lookup requires --auth-method=password or --auth-method=google")}
	email,err:=auth.NormalizeEmail(email)
	if err!=nil{return "",fmt.Errorf("a valid email is required")}
	rows,err:=pool.Query(ctx,"SELECT id::text FROM users WHERE email=$1 AND auth_method=$2 ORDER BY id LIMIT 2",email,method)
	if err!=nil{return "",fmt.Errorf("could not look up the account")}
	defer rows.Close()
	ids:=make([]string,0,2)
	for rows.Next(){
		var value string
		if err:=rows.Scan(&value);err!=nil{return "",fmt.Errorf("could not read the account")}
		ids=append(ids,value)
	}
	if rows.Err()!=nil{return "",fmt.Errorf("could not read the account")}
	if len(ids)==0{return "",fmt.Errorf("account not found")}
	if len(ids)!=1{return "",fmt.Errorf("email and method match multiple accounts; use --user-id")}
	return ids[0],nil
}

func Promote(ctx context.Context,pool *pgxpool.Pool,id string)(bool,error){
	var parsed pgtype.UUID
	if len(id)!=36 || parsed.Scan(id)!=nil{return false,fmt.Errorf("invalid user ID")}
	tx,err:=pool.Begin(ctx)
	if err!=nil{return false,fmt.Errorf("could not start account promotion")}
	defer func(){
		cleanup,cancel:=context.WithTimeout(context.Background(),3*time.Second)
		defer cancel()
		tx.Rollback(cleanup)
	}()
	var verified,enabled,promoted bool
	err=tx.QueryRow(ctx,`SELECT email_verified_at IS NOT NULL,disabled_at IS NULL,is_superadmin
		FROM users WHERE id=$1 FOR UPDATE`,id).Scan(&verified,&enabled,&promoted)
	if errors.Is(err,pgx.ErrNoRows){return false,fmt.Errorf("account not found")}
	if err!=nil{return false,fmt.Errorf("could not read the account")}
	if !verified || !enabled{return false,fmt.Errorf("account must be verified and enabled")}
	if promoted{return false,nil}
	if _,err:=tx.Exec(ctx,"UPDATE users SET is_superadmin=true,updated_at=now() WHERE id=$1",id);err!=nil{
		return false,fmt.Errorf("could not promote the account")
	}
	if _,err:=tx.Exec(ctx,"UPDATE sessions SET revoked_at=now() WHERE user_id=$1 AND revoked_at IS NULL",id);err!=nil{
		return false,fmt.Errorf("could not revoke previous sessions")
	}
	if err:=tx.Commit(ctx);err!=nil{return false,fmt.Errorf("could not commit account promotion")}
	return true,nil
}
