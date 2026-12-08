package httpapi

import(
	"bytes"
	"encoding/json"
	"image"
	"image/color"
	"image/draw"
	"image/jpeg"
	"image/png"
	"net/http/httptest"
	"net/url"
	"strings"
	"testing"
	"time"
	"unicode/utf8"

	"github.com/manuelsanta06/clubCast/server/internal/clubs"
)

func(f *clubFixture) createTeam(token,clubID,name string)clubs.Team{
	f.t.Helper()
	data:=f.call("POST","/v1/clubs/"+clubID+"/teams",token,map[string]string{"name":name},201)
	var team clubs.Team
	if err:=json.Unmarshal(data["team"],&team);err!=nil{f.t.Fatal(err)}
	return team
}

func(f *clubFixture) draft(token,clubID,home,away string)clubs.Match{
	f.t.Helper()
	data:=f.call("POST","/v1/clubs/"+clubID+"/matches",token,map[string]any{
		"home_team_id":home,"away_team_id":away,"scheduled_start_at":"2027-01-01T18:30:00-03:00",
	},201)
	var match clubs.Match
	if err:=json.Unmarshal(data["match"],&match);err!=nil{f.t.Fatal(err)}
	return match
}

func TestTeamAndMatchPreparationPermissions(t *testing.T){
	f:=clubTest(t)
	rootID,root:=f.user("root",true,true)
	adminID,admin:=f.user("admin",true,false)
	otherID,other:=f.user("other",true,false)
	parentID,parent:=f.user("parent",true,false)
	club:=f.create(root,"-preparation",adminID)
	foreign:=f.create(root,"-foreign",otherID)
	f.clubs.SetMember(f.ctx,rootID,club.ID,parentID,clubs.Permissions{CanBroadcast:true})
	path:="/v1/clubs/"+club.ID
	home:=f.createTeam(admin,club.ID,"SAGAB")
	away:=f.createTeam(admin,club.ID,"Gasoleras")
	foreignTeam:=f.createTeam(other,foreign.ID,"Foreign")
	f.call("POST",path+"/teams",parent,map[string]string{"name":"Denied"},403)
	f.call("POST",path+"/teams",root,map[string]string{"name":"No implicit admin"},404)
	f.call("GET",path+"/teams/"+home.ID,other,nil,404)
	large:=httptest.NewRequest("POST","https://api.example.test"+path+"/matches",strings.NewReader(`{}`+strings.Repeat(" ",64<<10)))
	large.Header.Set("Content-Type","application/json");large.Header.Set("Authorization","Bearer "+admin)
	largeResponse:=httptest.NewRecorder();f.handler.ServeHTTP(largeResponse,large)
	if largeResponse.Code!=413{t.Fatalf("oversized JSON with trailing whitespace returned %d, want 413",largeResponse.Code)}
	input:=map[string]any{"home_team_id":home.ID,"away_team_id":foreignTeam.ID,"scheduled_start_at":"2027-01-01T18:30:00Z"}
	f.call("POST",path+"/matches",admin,input,404)
	input["away_team_id"]=strings.ToUpper(home.ID)
	f.call("POST",path+"/matches",admin,input,400)
	// pgx's UUID scanner ignores the four separator positions. The API must not.
	input["away_team_id"]=strings.ReplaceAll(home.ID,"-","x")
	f.call("POST",path+"/matches",admin,input,400)
	match:=f.draft(admin,club.ID,home.ID,away.ID)
	if match.State!="draft" || match.Title!="SAGAB vs Gasoleras" || match.TitleIsCustom || match.PeriodDurationSeconds!=1500 || match.Countdown ||
		match.ScheduledStartAt.Format(time.RFC3339)!="2027-01-01T21:30:00Z"{t.Fatal("wrong draft defaults",match)}
	matchPath:=path+"/matches/"+match.ID
	if data:=f.call("GET",path+"/matches",parent,nil,200);string(data["matches"])!="[]"{t.Fatal("draft leaked to transmitter")}
	f.call("GET",matchPath,parent,nil,404)
	f.call("GET",matchPath,other,nil,404)
	f.call("PATCH",matchPath,parent,map[string]string{"title":"Denied"},403)
	f.call("GET",matchPath,root,nil,404)
	// A full Unicode description exceeds the default 8 KiB auth-body limit.
	f.call("PATCH",matchPath,admin,map[string]any{"description":strings.Repeat("ñ",5000),"period_duration_seconds":1200,"countdown":true},200)
	f.call("PATCH",path+"/teams/"+home.ID,admin,map[string]any{"name":"Nuevo SAGAB","is_active":false},200)
	data:=f.call("GET",matchPath,admin,nil,200)
	json.Unmarshal(data["match"],&match)
	if match.Home.Name!="Nuevo SAGAB" || match.Title!="Nuevo SAGAB vs Gasoleras" || match.PeriodDurationSeconds!=1200 || !match.Countdown{
		t.Fatal("team changes did not update the prepared match",match)
	}
	input["away_team_id"]=away.ID
	f.call("POST",path+"/matches",admin,input,409)
	f.call("PATCH",matchPath,admin,map[string]string{"title":"Final del club"},200)
	f.call("PATCH",path+"/teams/"+home.ID,admin,map[string]any{"name":"SAGAB actualizado","is_active":true},200)
	data=f.call("GET",matchPath,admin,nil,200);json.Unmarshal(data["match"],&match)
	if match.Title!="Final del club" || !match.TitleIsCustom || match.Home.Name!="SAGAB actualizado"{t.Fatal("custom title was overwritten")}
	f.call("PATCH",matchPath,admin,map[string]string{"title":""},200)
	second:=f.draft(admin,club.ID,away.ID,home.ID)
	f.call("PATCH",path+"/matches/"+second.ID,admin,map[string]string{"scheduled_start_at":"2027-01-02T00:00:00Z"},200)
	data=f.call("GET",path+"/matches?limit=1",admin,nil,200)
	var items []clubs.Match;var cursor string
	json.Unmarshal(data["matches"],&items);json.Unmarshal(data["next_cursor"],&cursor)
	if len(items)!=1 || items[0].ID!=match.ID || cursor==""{t.Fatal("matches not ordered by schedule")}
	data=f.call("GET",path+"/matches?limit=1&after="+url.QueryEscape(cursor),admin,nil,200)
	json.Unmarshal(data["matches"],&items)
	if len(items)!=1 || items[0].ID!=second.ID{t.Fatal("match pagination skipped or repeated an event")}
	f.call("PATCH",path+"/teams/"+home.ID,admin,map[string]string{"name":strings.Repeat("á",100)},200)
	data=f.call("GET",matchPath,admin,nil,200);json.Unmarshal(data["match"],&match)
	if utf8.RuneCountInString(match.Title)!=100 || !strings.HasSuffix(match.Title," vs Gasoleras"){
		t.Fatal("automatic title lost an opponent or split Unicode",match.Title)
	}
	f.call("POST",matchPath+"/cancel",admin,map[string]any{},200)
	f.call("POST",matchPath+"/cancel",admin,map[string]any{},200)
	f.call("PATCH",matchPath,admin,map[string]string{"title":"Cannot edit canceled"},409)
	data=f.call("GET",path+"/matches",admin,nil,200);json.Unmarshal(data["matches"],&items)
	if len(items)!=1 || items[0].ID!=second.ID{t.Fatal("canceled match remains in default list")}
	f.call("PATCH","/v1/admin/clubs/"+club.ID,root,map[string]bool{"is_active":false},200)
	f.call("POST",path+"/teams",admin,map[string]string{"name":"Inactive"},409)
	f.call("GET",matchPath,admin,nil,200)
}

func TestTeamBadgesAndReusableCatalogIdentity(t *testing.T){
	f:=clubTest(t)
	_,root:=f.user("root",true,true)
	firstID,first:=f.user("first",true,false)
	secondID,second:=f.user("second",true,false)
	firstClub:=f.create(root,"-first",firstID)
	secondClub:=f.create(root,"-second",secondID)
	home:=f.createTeam(first,firstClub.ID,"Shared identity")
	away:=f.createTeam(first,firstClub.ID,"Local opponent")
	other:=f.createTeam(second,secondClub.ID,"Other opponent")
	match:=f.draft(first,firstClub.ID,home.ID,away.ID)
	path:="/v1/clubs/"+firstClub.ID
	imageData:=image.NewNRGBA(image.Rect(0,0,800,400))
	draw.Draw(imageData,imageData.Bounds(),image.NewUniform(color.NRGBA{R:255,A:128}),image.Point{},draw.Src)
	var original bytes.Buffer
	png.Encode(&original,imageData)
	contentType:="image/png"
	upload:=func(data []byte,token string,status int)clubs.Team{
		t.Helper()
		r:=httptest.NewRequest("PUT","https://api.example.test"+path+"/teams/"+home.ID+"/badge",bytes.NewReader(data))
		r.Header.Set("Content-Type",contentType);r.Header.Set("Authorization","Bearer "+token)
		w:=httptest.NewRecorder();f.handler.ServeHTTP(w,r)
		if w.Code!=status{t.Fatalf("badge upload: %d, want %d: %s",w.Code,status,w.Body.String())}
		var result struct{Team clubs.Team `json:"team"`};json.Unmarshal(w.Body.Bytes(),&result)
		return result.Team
	}
	upload(original.Bytes(),second,404)
	home=upload(original.Bytes(),first,200)
	if home.BadgeID==nil{t.Fatal("no normalized badge reference")}
	badgePath:=path+"/badges/"+*home.BadgeID
	request:=func(token,requestPath string,conditional bool,status int)[]byte{
		t.Helper()
		r:=httptest.NewRequest("GET","https://api.example.test"+requestPath,nil)
		r.Header.Set("Authorization","Bearer "+token)
		if conditional{r.Header.Set("If-None-Match",`"`+*home.BadgeID+`"`)}
		w:=httptest.NewRecorder();f.handler.ServeHTTP(w,r)
		if w.Code!=status{t.Fatalf("badge read: %d, want %d: %s",w.Code,status,w.Body.String())}
		return w.Body.Bytes()
	}
	decoded,err:=png.Decode(bytes.NewReader(request(first,badgePath,false,200)))
	if err!=nil || decoded.Bounds().Dx()!=256 || decoded.Bounds().Dy()!=256{t.Fatal("badge not normalized",err)}
	_,_,_,alpha:=decoded.At(0,0).RGBA()
	if alpha!=0{t.Fatal("badge was stretched instead of padded transparently")}
	request(first,badgePath,true,304)
	request(second,badgePath,true,404)
	upload([]byte("invalid image"),first,400)
	upload(make([]byte,clubs.MaxBadgeUpload+1),first,413)
	var tooWide bytes.Buffer
	png.Encode(&tooWide,image.NewNRGBA(image.Rect(0,0,4097,1)))
	upload(tooWide.Bytes(),first,400)
	var jpegData bytes.Buffer
	jpeg.Encode(&jpegData,imageData,nil)
	contentType="image/jpeg"
	home=upload(jpegData.Bytes(),first,200)
	contentType="image/png"
	request(first,badgePath,false,404)
	badgePath=path+"/badges/"+*home.BadgeID
	if _,err:=png.Decode(bytes.NewReader(request(first,badgePath,false,200)));err!=nil{t.Fatal("JPEG was not normalized to PNG",err)}
	// Future sharing reuses an ID through this relation; there is no sharing API yet.
	if _,err:=f.pool.Exec(f.ctx,"INSERT INTO club_teams(club_id,team_id) VALUES($1,$2)",secondClub.ID,home.ID);err!=nil{t.Fatal(err)}
	secondMatch:=f.draft(second,secondClub.ID,home.ID,other.ID)
	if secondMatch.Home.BadgeID==nil || *secondMatch.Home.BadgeID!=*home.BadgeID{t.Fatal("shared catalog duplicated a badge")}
	f.call("PATCH","/v1/clubs/"+secondClub.ID+"/teams/"+home.ID,second,map[string]string{"name":"Cannot rename another owner's identity"},404)
	f.call("PATCH","/v1/clubs/"+secondClub.ID+"/teams/"+home.ID,second,map[string]bool{"is_active":false},200)
	current,err:=f.clubs.Team(f.ctx,firstID,firstClub.ID,home.ID)
	if err!=nil || !current.IsActive{t.Fatal("archival affected another club's catalog",err)}
	f.call("PATCH","/v1/clubs/"+secondClub.ID+"/teams/"+home.ID,second,map[string]bool{"is_active":true},200)
	request(second,"/v1/clubs/"+secondClub.ID+"/badges/"+*home.BadgeID,false,200)
	f.call("PATCH",path+"/teams/"+home.ID,first,map[string]string{"name":"Updated identity"},200)
	data:=f.call("GET",path+"/matches/"+match.ID,first,nil,200);json.Unmarshal(data["match"],&match)
	if match.Home.Name!="Updated identity" || match.Home.BadgeID==nil{t.Fatal("prepared match did not use current identity")}
	f.call("DELETE",path+"/teams/"+home.ID+"/badge",first,nil,200)
	request(first,badgePath,false,404)
	data=f.call("GET","/v1/clubs/"+secondClub.ID+"/matches/"+secondMatch.ID,second,nil,200)
	json.Unmarshal(data["match"],&secondMatch)
	if secondMatch.Home.BadgeID!=nil{t.Fatal("prepared match retained a copied badge")}
}
