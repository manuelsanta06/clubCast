package httpapi

import(
	"encoding/json"
	"errors"
	"net/url"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/manuelsanta06/clubCast/server/internal/clubs"
	"github.com/manuelsanta06/clubCast/server/internal/config"
)

func(f *clubFixture) invitation(token,clubID string)(clubs.Invitation,string){
	f.t.Helper()
	data:=f.call("POST","/v1/clubs/"+clubID+"/invitations",token,map[string]any{},201)
	var item clubs.Invitation
	var link string
	json.Unmarshal(data["invitation"],&item);json.Unmarshal(data["url"],&link)
	parsed,err:=url.Parse(link)
	if err!=nil || parsed.Host!="join.example.test"{f.t.Fatal("invalid invitation URL")}
	return item,strings.TrimPrefix(parsed.Path,"/invite/")
}

func TestInvitationSingleUseAndPermissionPreservation(t *testing.T){
	f:=clubTest(t)
	_,root:=f.user("root",true,true)
	ownerID,owner:=f.user("owner",true,false)
	oneID,one:=f.user("one",true,false)
	twoID,two:=f.user("two",true,false)
	_,pending:=f.user("pending",false,false)
	club:=f.create(root,"-invitations",ownerID)
	item,secret:=f.invitation(owner,club.ID)
	if delta:=item.ExpiresAt.Sub(item.CreatedAt);delta!=10*time.Hour{t.Fatal("invitation does not last 10 hours",delta)}
	body:=map[string]string{"token":secret}
	f.call("GET","/invite/"+secret,"",nil,200)
	f.call("GET","/.well-known/assetlinks.json","",nil,200)
	f.call("GET","/.well-known/apple-app-site-association","",nil,200)
	f.call("POST","/v1/invitations/preview",pending,body,403)
	f.call("POST","/v1/invitations/preview",one,body,200)
	var consumed bool
	f.pool.QueryRow(f.ctx,"SELECT accepted_at IS NOT NULL FROM club_invitations WHERE id=$1",item.ID).Scan(&consumed)
	if consumed{t.Fatal("opening/previewing an invitation consumed it")}
	f.call("POST","/v1/clubs/"+club.ID+"/invitations",one,map[string]any{},404)
	var group sync.WaitGroup
	type result struct{id string;err error}
	results:=make(chan result,2)
	for _,id:=range []string{oneID,twoID}{group.Go(func(){_,err:=f.clubs.AcceptInvitation(f.ctx,id,secret);results<-result{id,err}})}
	group.Wait();close(results)
	winner:=""
	for result:=range results{
		if result.err==nil{if winner!=""{t.Fatal("two accounts consumed one invitation")};winner=result.id;continue}
		var problem *clubs.Error
		if !errors.As(result.err,&problem) || problem.Code!="invitation_used"{t.Fatal(result.err)}
	}
	if winner==""{t.Fatal("no account could accept the invitation")}
	winnerToken,loserToken:=one,two
	if winner==twoID{winnerToken,loserToken=two,one}
	f.call("POST","/v1/invitations/accept",winnerToken,body,200)
	// A restart after a lost accept response previews again before retrying.
	f.call("POST","/v1/invitations/preview",winnerToken,body,200)
	f.call("POST","/v1/invitations/preview",loserToken,body,409)
	f.call("POST","/v1/invitations/accept",loserToken,body,409)
	f.call("DELETE","/v1/clubs/"+club.ID+"/broadcasters/"+winner,owner,nil,204)
	f.call("POST","/v1/invitations/accept",winnerToken,body,409)
	f.call("POST","/v1/invitations/preview",winnerToken,body,409)
	_,ownSecret:=f.invitation(owner,club.ID)
	f.call("POST","/v1/invitations/accept",owner,map[string]string{"token":ownSecret},200)
	f.call("DELETE","/v1/clubs/"+club.ID+"/broadcasters/"+ownerID,owner,nil,204)
	current,err:=f.clubs.Get(f.ctx,ownerID,club.ID)
	if err!=nil || !current.Membership.IsAdmin || current.Membership.CanBroadcast{t.Fatal("broadcast removal changed administrator rights",err)}
	f.call("POST","/v1/invitations/accept",owner,map[string]string{"token":ownSecret},409)
}

func TestInvitationRevocationExpiryAndClubIsolation(t *testing.T){
	t.Setenv("INVITATION_BASE_URL","https://join.example.test")
	t.Setenv("APP_DOWNLOAD_URL","https://play.google.com/store/apps/details?id=com.example.app")
	if _,err:=config.LoadInvitations();err!=nil{t.Fatal("valid store URL was rejected",err)}
	f:=clubTest(t)
	_,root:=f.user("root",true,true)
	ownerID,owner:=f.user("owner",true,false)
	otherID,other:=f.user("other",true,false)
	_,parent:=f.user("parent",true,false)
	club:=f.create(root,"-first",ownerID)
	second:=f.create(root,"-second",otherID)
	item,secret:=f.invitation(owner,club.ID)
	f.call("DELETE","/v1/clubs/"+club.ID+"/invitations/"+item.ID,other,nil,404)
	f.call("DELETE","/v1/clubs/"+second.ID+"/invitations/"+item.ID,other,nil,404)
	f.call("GET","/v1/clubs/"+club.ID+"/invitations",parent,nil,404)
	f.call("DELETE","/v1/clubs/"+club.ID+"/invitations/"+item.ID,owner,nil,204)
	f.call("POST","/v1/invitations/accept",parent,map[string]string{"token":secret},410)
	expired,expiredSecret:=f.invitation(owner,club.ID)
	if _,err:=f.pool.Exec(f.ctx,`UPDATE club_invitations SET created_at=now()-interval '11 hours',expires_at=now()-interval '1 hour' WHERE id=$1`,expired.ID);err!=nil{t.Fatal(err)}
	f.call("POST","/v1/invitations/accept",parent,map[string]string{"token":expiredSecret},410)
	_,pausedSecret:=f.invitation(owner,club.ID)
	f.call("PATCH","/v1/admin/clubs/"+club.ID,root,map[string]bool{"is_active":false},200)
	f.call("POST","/v1/invitations/accept",parent,map[string]string{"token":pausedSecret},409)
	f.call("POST","/v1/clubs/"+club.ID+"/invitations",owner,map[string]any{},409)
	f.call("PATCH","/v1/admin/clubs/"+club.ID,root,map[string]bool{"is_active":true},200)
	f.call("POST","/v1/invitations/accept",parent,map[string]string{"token":pausedSecret},200)
}
