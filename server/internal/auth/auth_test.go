package auth

import(
	"context"
	"crypto/rand"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"os"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
)

type testMailbox struct{code string}
func(m *testMailbox) SendVerification(ctx context.Context,email string,code string,minutes int)error{m.code=code;return nil}

func testService(t *testing.T)(context.Context,*Service,*testMailbox,string){
	t.Helper()
	url:=os.Getenv("TEST_DATABASE_URL")
	if url==""{t.Skip("set TEST_DATABASE_URL to a dedicated, migrated test database")}
	ctx,cancel:=context.WithTimeout(context.Background(),20*time.Second)
	t.Cleanup(cancel)
	pool,err:=pgxpool.New(ctx,url)
	if err!=nil{t.Fatal(err)}
	t.Cleanup(pool.Close)
	secret:=make([]byte,32)
	if _,err:=rand.Read(secret);err!=nil{t.Fatal(err)}
	mailbox:=&testMailbox{}
	service,err:=New(ctx,pool,mailbox,secret,slog.New(slog.NewTextHandler(io.Discard,nil)))
	if err!=nil{t.Fatal(err)}
	email:=fmt.Sprintf("auth-%d@example.test",time.Now().UnixNano())
	t.Cleanup(func(){pool.Exec(context.Background(),"DELETE FROM users WHERE email=$1",email)})
	return ctx,service,mailbox,email
}

func TestVerificationAttemptsAndSingleUse(t *testing.T){
	ctx,service,inbox,email:=testService(t)
	password:="a long test password for clubCast"
	verification,err:=service.Register(ctx,email,password,"Test user")
	if err!=nil{t.Fatal(err)}
	code:=inbox.code
	wrong:="000000"
	if code==wrong{wrong="111111"}
	for attempt:=0;attempt<5;attempt++{
		if _,err:=service.Verify(ctx,verification.ID,wrong,"");err==nil{t.Fatal("incorrect code was accepted")}
	}
	if _,err:=service.Verify(ctx,verification.ID,code,"");err==nil{t.Fatal("attempt limit was bypassed")}
	verification,err=service.Register(ctx,email,password,"Test user")
	if err!=nil{t.Fatal(err)}
	code=inbox.code
	var wait sync.WaitGroup
	results:=make(chan error,2)
	for count:=0;count<2;count++{
		wait.Go(func(){_,err:=service.Verify(ctx,verification.ID,code,"");results<-err})
	}
	wait.Wait()
	close(results)
	successes:=0
	for err:=range results{if err==nil{successes++}}
	if successes!=1{t.Fatalf("verification succeeded %d times",successes)}
}

func TestSeparateAccountsAndRegistrationCredentials(t *testing.T){
	ctx,service,inbox,email:=testService(t)
	_,err:=service.pool.Exec(ctx,`INSERT INTO users(auth_method,email,display_name,google_subject,email_verified_at,is_superadmin)
		VALUES('google',$1,'Google account',$1,now(),true)`,email)
	if err!=nil{t.Fatal(err)}
	attackerPassword:="an unrelated pending registration password"
	if _,err:=service.Register(ctx,email,attackerPassword,"Pending account");err!=nil{t.Fatal(err)}
	oldSession,err:=service.Login(ctx,email,attackerPassword,"")
	if err!=nil{t.Fatal(err)}
	password:="the actual owner password for clubCast"
	verification,err:=service.Register(ctx,email,password,"Owner")
	if err!=nil{t.Fatal(err)}
	result,err:=service.Verify(ctx,verification.ID,inbox.code,"Phone")
	if err!=nil{t.Fatal(err)}
	if result.User.AuthMethod!="password" || result.User.IsSuperadmin || result.User.DisplayName!="Owner" || !result.User.EmailVerified{
		t.Fatal("Google privileges or pending credentials leaked into the verified password account")
	}
	if _,err:=service.Authenticate(ctx,oldSession.Token);err==nil{t.Fatal("old unverified session survived verification")}
	if _,err:=service.Login(ctx,email,attackerPassword,"");err==nil{t.Fatal("previous pending password survived verification")}
	if _,err:=service.Login(ctx,email,password,"");err!=nil{t.Fatal(err)}
	if err:=service.Logout(ctx,result.Token);err!=nil{t.Fatal(err)}
	_,err=service.Authenticate(ctx,result.Token)
	var problem *Error
	if !errors.As(err,&problem) || problem.Code!="unauthorized"{t.Fatal("logout did not revoke the session")}
}
