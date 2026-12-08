package httpapi

import(
	"bytes"
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"os"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/manuelsanta06/clubCast/server/internal/admin"
	"github.com/manuelsanta06/clubCast/server/internal/auth"
	"github.com/manuelsanta06/clubCast/server/internal/clubs"
	"github.com/manuelsanta06/clubCast/server/internal/config"
)

type clubMailbox struct{}
func(clubMailbox) SendVerification(context.Context,string,string,int)error{return nil}

type clubFixture struct{
	t *testing.T
	ctx context.Context
	pool *pgxpool.Pool
	clubs *clubs.Service
	auth *auth.Service
	handler http.Handler
	prefix string
}

func clubTest(t *testing.T)*clubFixture{
	t.Helper()
	url:=os.Getenv("TEST_DATABASE_URL")
	if url==""{t.Skip("set TEST_DATABASE_URL to a dedicated, migrated test database")}
	ctx,cancel:=context.WithTimeout(context.Background(),20*time.Second)
	t.Cleanup(cancel)
	pool,err:=pgxpool.New(ctx,url)
	if err!=nil{t.Fatal(err)}
	t.Cleanup(pool.Close)
	logger:=slog.New(slog.NewTextHandler(io.Discard,nil))
	accounts,err:=auth.New(ctx,pool,clubMailbox{},bytes.Repeat([]byte{1},32),logger)
	if err!=nil{t.Fatal(err)}
	clubService,err:=clubs.New(ctx,pool,logger)
	if err!=nil{t.Fatal(err)}
	server,err:=New("127.0.0.1:0",pool,accounts,clubService,config.Auth{
		CookieSecure:true,WebOrigins:[]string{"https://app.example.test"},
	},logger,config.Invitations{BaseURL:"https://join.example.test",AndroidPackage:"com.example.app",
		AndroidFingerprints:[]string{"AA:BB"},AppleAppID:"TEAMID1234.com.example.app"})
	if err!=nil{t.Fatal(err)}
	f:=&clubFixture{t:t,ctx:ctx,pool:pool,clubs:clubService,auth:accounts,handler:server.Handler,
		prefix:fmt.Sprintf("club-test-%d",time.Now().UnixNano())}
	t.Cleanup(func(){
		cleanup,stop:=context.WithTimeout(context.Background(),5*time.Second)
		defer stop()
		pool.Exec(cleanup,"DELETE FROM matches WHERE club_id IN (SELECT id FROM clubs WHERE name LIKE $1)",f.prefix+"%")
		pool.Exec(cleanup,"DELETE FROM club_teams WHERE club_id IN (SELECT id FROM clubs WHERE name LIKE $1)",f.prefix+"%")
		pool.Exec(cleanup,`WITH removed AS (DELETE FROM teams WHERE created_by_club_id IN
			(SELECT id FROM clubs WHERE name LIKE $1) RETURNING badge_id)
			DELETE FROM team_badges b USING removed r WHERE b.id=r.badge_id`,f.prefix+"%")
		pool.Exec(cleanup,"DELETE FROM club_invitations WHERE club_id IN (SELECT id FROM clubs WHERE name LIKE $1)",f.prefix+"%")
		pool.Exec(cleanup,"DELETE FROM club_memberships WHERE club_id IN (SELECT id FROM clubs WHERE name LIKE $1)",f.prefix+"%")
		pool.Exec(cleanup,"DELETE FROM clubs WHERE name LIKE $1",f.prefix+"%")
		pool.Exec(cleanup,"DELETE FROM users WHERE email LIKE $1",f.prefix+"%")
	})
	return f
}

func(f *clubFixture) user(name string,verified bool,global bool)(string,string){
	f.t.Helper()
	var id string
	err:=f.pool.QueryRow(f.ctx,`INSERT INTO users(auth_method,email,display_name,password_hash,email_verified_at,is_superadmin)
		VALUES('password',$1,$2,'unused-test-hash',CASE WHEN $3 THEN now() END,$4) RETURNING id::text`,
		f.prefix+"-"+name+"@example.test",name,verified,global).Scan(&id)
	if err!=nil{f.t.Fatal(err)}
	return id,f.token(id)
}

func(f *clubFixture) token(id string)string{
	f.t.Helper()
	buffer:=make([]byte,32)
	if _,err:=rand.Read(buffer);err!=nil{f.t.Fatal(err)}
	token:=base64.RawURLEncoding.EncodeToString(buffer)
	hash:=sha256.Sum256([]byte(token))
	if _,err:=f.pool.Exec(f.ctx,`INSERT INTO sessions(user_id,token_hash,expires_at) VALUES($1,$2,now()+interval '1 day')`,id,hash[:]);err!=nil{f.t.Fatal(err)}
	return token
}

func(f *clubFixture) call(method string,path string,token string,body any,status int)map[string]json.RawMessage{
	f.t.Helper()
	var encoded []byte
	if body!=nil{var err error;encoded,err=json.Marshal(body);if err!=nil{f.t.Fatal(err)}}
	r:=httptest.NewRequest(method,"https://api.example.test"+path,bytes.NewReader(encoded))
	if token!=""{r.Header.Set("Authorization","Bearer "+token)}
	if body!=nil{r.Header.Set("Content-Type","application/json")}
	w:=httptest.NewRecorder()
	f.handler.ServeHTTP(w,r)
	if w.Code!=status{f.t.Fatalf("%s %s: status %d, want %d: %s",method,path,w.Code,status,w.Body.String())}
	data:=map[string]json.RawMessage{}
	if bytes.HasPrefix(bytes.TrimSpace(w.Body.Bytes()),[]byte("{")) && w.Header().Get("Content-Type")=="application/json; charset=utf-8"{
		if err:=json.Unmarshal(w.Body.Bytes(),&data);err!=nil{f.t.Fatal(err)}
	}
	return data
}

func(f *clubFixture) create(token string,name string,owner string)clubs.Club{
	f.t.Helper()
	data:=f.call("POST","/v1/admin/clubs",token,map[string]any{"name":f.prefix+name,"admin_user_id":owner},201)
	var club clubs.Club
	if err:=json.Unmarshal(data["club"],&club);err!=nil{f.t.Fatal(err)}
	return club
}

func TestClubAuthorizationAndReactivation(t *testing.T){
	f:=clubTest(t)
	_,root:=f.user("root",true,true)
	aliceID,alice:=f.user("alice",true,false)
	bobID,bob:=f.user("bob",true,false)
	parentID,parent:=f.user("parent",true,false)
	pendingID,pending:=f.user("pending",false,false)
	first:=f.create(root,"-first",aliceID)
	second:=f.create(root,"-second",bobID)
	f.call("POST","/v1/admin/clubs",root,map[string]string{"name":f.prefix+"-invalid-owner","admin_user_id":pendingID},409)
	f.call("GET","/v1/clubs","",nil,401)
	f.call("GET","/v1/clubs",pending,nil,403)
	f.call("GET","/v1/admin/clubs",alice,nil,403)
	f.call("POST","/v1/admin/clubs",alice,map[string]string{"name":"Forbidden","admin_user_id":aliceID},403)
	f.call("GET","/v1/clubs/"+second.ID,alice,nil,404)
	f.call("GET","/v1/clubs/"+first.ID+"/members",bob,nil,404)
	data:=f.call("GET","/v1/clubs",root,nil,200)
	if string(data["clubs"])!="[]"{t.Fatal("global privileges created implicit club membership")}
	data=f.call("GET","/v1/admin/clubs?limit=1",root,nil,200)
	var cursor string
	json.Unmarshal(data["next_cursor"],&cursor)
	if !clubs.ValidID(cursor){t.Fatal("club pagination did not return a cursor")}
	f.call("GET","/v1/admin/clubs?limit=1&after="+cursor,root,nil,200)
	data=f.call("GET","/v1/clubs",alice,nil,200)
	var own []clubs.Club
	json.Unmarshal(data["clubs"],&own)
	if len(own)!=1 || own[0].ID!=first.ID || !own[0].Membership.IsAdmin || own[0].Membership.CanBroadcast{
		t.Fatal("club list leaked another club or granted broadcasting to an administrator")
	}
	path:="/v1/admin/clubs/"+first.ID+"/members/"+parentID
	f.call("PUT",path,alice,map[string]bool{"is_admin":true,"can_broadcast":true},403)
	f.call("PUT",path,root,map[string]bool{"is_admin":false,"can_broadcast":true},200)
	f.call("GET","/v1/clubs/"+first.ID+"/members",parent,nil,404)
	f.call("PATCH","/v1/admin/clubs/"+first.ID,root,map[string]bool{"is_active":false},200)
	data=f.call("GET","/v1/clubs/"+first.ID,parent,nil,200)
	var paused clubs.Club
	json.Unmarshal(data["club"],&paused)
	if paused.IsActive || paused.DeactivatedAt==nil || !paused.Membership.CanBroadcast{t.Fatal("deactivation lost membership or failed to expose the disabled state")}
	f.call("PATCH","/v1/admin/clubs/"+first.ID,root,map[string]bool{"is_active":true},200)
	data=f.call("GET","/v1/clubs/"+first.ID,alice,nil,200)
	json.Unmarshal(data["club"],&paused)
	if !paused.IsActive || paused.DeactivatedAt!=nil || !paused.Membership.IsAdmin{t.Fatal("reactivation did not restore access without changing membership")}
	f.call("DELETE",path,root,nil,204)
	f.call("GET","/v1/clubs/"+first.ID,parent,nil,404)
	f.call("DELETE","/v1/admin/clubs/"+first.ID,root,nil,405)
	f.call("PATCH","/v1/admin/clubs/"+first.ID,root,map[string]any{"is_superadmin":true},400)
	preflight:=httptest.NewRequest("OPTIONS","https://api.example.test/v1/admin/clubs/"+first.ID,nil)
	preflight.Header.Set("Origin","https://app.example.test")
	preflight.Header.Set("Access-Control-Request-Method","PATCH")
	w:=httptest.NewRecorder()
	f.handler.ServeHTTP(w,preflight)
	if w.Code!=204 || w.Header().Get("Access-Control-Allow-Methods")!="GET, POST, PUT, PATCH, DELETE, OPTIONS"{t.Fatal("browser clients cannot use club mutations")}
}

func TestConcurrentAdministratorRemoval(t *testing.T){
	f:=clubTest(t)
	rootID,_:=f.user("root",true,true)
	firstID,_:=f.user("first",true,false)
	secondID,_:=f.user("second",true,false)
	club,err:=f.clubs.Create(f.ctx,rootID,f.prefix+"-club",firstID)
	if err!=nil{t.Fatal(err)}
	if _,err:=f.clubs.SetMember(f.ctx,rootID,club.ID,secondID,clubs.Permissions{IsAdmin:true});err!=nil{t.Fatal(err)}
	var group sync.WaitGroup
	results:=make(chan error,2)
	for _,id:=range []string{firstID,secondID}{group.Go(func(){results<-f.clubs.RemoveMember(f.ctx,rootID,club.ID,id)})}
	group.Wait()
	close(results)
	successes:=0
	for err:=range results{
		if err==nil{successes++;continue}
		var problem *clubs.Error
		if !errors.As(err,&problem) || problem.Code!="last_club_admin"{t.Fatal(err)}
	}
	if successes!=1{t.Fatalf("removed %d of the final two administrators",successes)}
}

func TestExplicitSuperadminPromotion(t *testing.T){
	f:=clubTest(t)
	id,token:=f.user("owner",true,false)
	pendingID,_:=f.user("pending",false,false)
	if _,err:=admin.Promote(f.ctx,f.pool,pendingID);err==nil{t.Fatal("unverified account was promoted")}
	var email string
	f.pool.QueryRow(f.ctx,"SELECT email FROM users WHERE id=$1",id).Scan(&email)
	var googleID string
	err:=f.pool.QueryRow(f.ctx,`INSERT INTO users(auth_method,email,display_name,google_subject,email_verified_at)
		VALUES('google',$1,'Separate Google account',$1,now()) RETURNING id::text`,email).Scan(&googleID)
	if err!=nil{t.Fatal(err)}
	resolved,err:=admin.Resolve(f.ctx,f.pool,"",email,"password")
	if err!=nil || resolved!=id{t.Fatal("email lookup did not identify the exact password account")}
	if _,err:=admin.Resolve(f.ctx,f.pool,"",email,"");err==nil{t.Fatal("email lookup accepted an ambiguous method")}
	changed,err:=admin.Promote(f.ctx,f.pool,resolved)
	if err!=nil || !changed{t.Fatal("explicit promotion failed",err)}
	if _,err:=f.auth.Authenticate(f.ctx,token);err==nil{t.Fatal("pre-promotion session acquired global privileges")}
	var inherited bool
	if err:=f.pool.QueryRow(f.ctx,"SELECT is_superadmin FROM users WHERE id=$1",googleID).Scan(&inherited);err!=nil || inherited{
		t.Fatal("promotion leaked to the separate Google account")
	}
	fresh:=f.token(id)
	if changed,err:=admin.Promote(f.ctx,f.pool,id);err!=nil || changed{t.Fatal("repeated promotion was not idempotent")}
	if session,err:=f.auth.Authenticate(f.ctx,fresh);err!=nil || !session.User.IsSuperadmin{t.Fatal("new privileged session is invalid")}
}
