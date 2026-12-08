package httpapi

import(
	"bytes"
	"errors"
	"io"
	"mime"
	"net/http"
	"strconv"
	"time"

	"github.com/manuelsanta06/clubCast/server/internal/auth"
	"github.com/manuelsanta06/clubCast/server/internal/clubs"
)

func(h *clubHandlers) preparationRoutes(router *http.ServeMux){
	router.Handle("GET /v1/clubs/{clubID}/teams",h.authorized(false,h.teams))
	router.Handle("POST /v1/clubs/{clubID}/teams",h.authorized(false,h.createTeam))
	router.Handle("GET /v1/clubs/{clubID}/teams/{teamID}",h.authorized(false,h.team))
	router.Handle("PATCH /v1/clubs/{clubID}/teams/{teamID}",h.authorized(false,h.updateTeam))
	router.Handle("PUT /v1/clubs/{clubID}/teams/{teamID}/badge",h.authorized(false,h.setBadge))
	router.Handle("DELETE /v1/clubs/{clubID}/teams/{teamID}/badge",h.authorized(false,h.removeBadge))
	router.Handle("GET /v1/clubs/{clubID}/badges/{badgeID}",h.authorized(false,h.badge))
	router.Handle("GET /v1/clubs/{clubID}/matches",h.authorized(false,h.matches))
	router.Handle("POST /v1/clubs/{clubID}/matches",h.authorized(false,h.createMatch))
	router.Handle("GET /v1/clubs/{clubID}/matches/{matchID}",h.authorized(false,h.match))
	router.Handle("PATCH /v1/clubs/{clubID}/matches/{matchID}",h.authorized(false,h.updateMatch))
	router.Handle("POST /v1/clubs/{clubID}/matches/{matchID}/cancel",h.authorized(false,h.cancelMatch))
}

func(h *clubHandlers) teams(w http.ResponseWriter,r *http.Request,user auth.User){
	after,limit,ok:=pagination(w,r)
	if !ok{return}
	includeInactive:=false
	if value:=r.URL.Query().Get("include_inactive");value!=""{
		parsed,err:=strconv.ParseBool(value)
		if err!=nil{writeError(w,http.StatusBadRequest,"invalid_team_filter");return}
		includeInactive=parsed
	}
	items,err:=h.service.Teams(r.Context(),user.ID,r.PathValue("clubID"),after,limit,includeInactive)
	if err!=nil{h.fail(w,r,err);return}
	next:=""
	if len(items)>limit{items=items[:limit];next=items[len(items)-1].ID}
	writeJSON(w,http.StatusOK,map[string]any{"teams":items,"next_cursor":next})
}

func(h *clubHandlers) team(w http.ResponseWriter,r *http.Request,user auth.User){
	team,err:=h.service.Team(r.Context(),user.ID,r.PathValue("clubID"),r.PathValue("teamID"))
	if err!=nil{h.fail(w,r,err);return}
	writeJSON(w,http.StatusOK,map[string]any{"team":team})
}

func(h *clubHandlers) createTeam(w http.ResponseWriter,r *http.Request,user auth.User){
	var input struct{Name string `json:"name"`}
	if !decode(w,r,&input){return}
	team,err:=h.service.CreateTeam(r.Context(),user.ID,r.PathValue("clubID"),input.Name)
	if err!=nil{h.fail(w,r,err);return}
	writeJSON(w,http.StatusCreated,map[string]any{"team":team})
}

func(h *clubHandlers) updateTeam(w http.ResponseWriter,r *http.Request,user auth.User){
	var input struct{Name *string `json:"name"`;IsActive *bool `json:"is_active"`}
	if !decode(w,r,&input){return}
	team,err:=h.service.UpdateTeam(r.Context(),user.ID,r.PathValue("clubID"),r.PathValue("teamID"),
		clubs.TeamUpdate{Name:input.Name,IsActive:input.IsActive})
	if err!=nil{h.fail(w,r,err);return}
	writeJSON(w,http.StatusOK,map[string]any{"team":team})
}

func(h *clubHandlers) setBadge(w http.ResponseWriter,r *http.Request,user auth.User){
	content,_,err:=mime.ParseMediaType(r.Header.Get("Content-Type"))
	if err!=nil || (content!="image/png" && content!="image/jpeg"){writeError(w,http.StatusUnsupportedMediaType,"badge_image_required");return}
	if err:=h.auth.service.Limit(r.Context(),"badge-upload",user.ID);err!=nil{h.auth.fail(w,r,err);return}
	data,err:=io.ReadAll(http.MaxBytesReader(w,r.Body,clubs.MaxBadgeUpload))
	if err!=nil{
		var maximum *http.MaxBytesError
		if errors.As(err,&maximum){writeError(w,http.StatusRequestEntityTooLarge,"badge_too_large")}else{writeError(w,http.StatusBadRequest,"invalid_badge")}
		return
	}
	h.saveBadge(w,r,user,data)
}

func(h *clubHandlers) removeBadge(w http.ResponseWriter,r *http.Request,user auth.User){h.saveBadge(w,r,user,nil)}

func(h *clubHandlers) saveBadge(w http.ResponseWriter,r *http.Request,user auth.User,data []byte){
	team,err:=h.service.SetTeamBadge(r.Context(),user.ID,r.PathValue("clubID"),r.PathValue("teamID"),data)
	if err!=nil{h.fail(w,r,err);return}
	writeJSON(w,http.StatusOK,map[string]any{"team":team})
}

func(h *clubHandlers) badge(w http.ResponseWriter,r *http.Request,user auth.User){
	data,err:=h.service.Badge(r.Context(),user.ID,r.PathValue("clubID"),r.PathValue("badgeID"))
	if err!=nil{h.fail(w,r,err);return}
	w.Header().Set("Content-Type","image/png")
	w.Header().Set("Cache-Control","private, no-cache")
	w.Header().Set("X-Content-Type-Options","nosniff")
	// Authorization precedes conditional HTTP handling, including cached images.
	w.Header().Set("ETag",`"`+r.PathValue("badgeID")+`"`)
	http.ServeContent(w,r,"badge.png",time.Time{},bytes.NewReader(data))
}

func(h *clubHandlers) matches(w http.ResponseWriter,r *http.Request,user auth.User){
	limit,ok:=pageLimit(w,r)
	if !ok{return}
	state:=r.URL.Query().Get("state")
	if state==""{state="draft"}
	items,err:=h.service.Matches(r.Context(),user.ID,r.PathValue("clubID"),r.URL.Query().Get("after"),limit,state)
	if err!=nil{h.fail(w,r,err);return}
	next:=""
	if len(items)>limit{items=items[:limit];next=clubs.MatchCursor(items[len(items)-1])}
	writeJSON(w,http.StatusOK,map[string]any{"matches":items,"next_cursor":next})
}

func(h *clubHandlers) match(w http.ResponseWriter,r *http.Request,user auth.User){
	match,err:=h.service.Match(r.Context(),user.ID,r.PathValue("clubID"),r.PathValue("matchID"))
	if err!=nil{h.fail(w,r,err);return}
	writeJSON(w,http.StatusOK,map[string]any{"match":match})
}

func(h *clubHandlers) createMatch(w http.ResponseWriter,r *http.Request,user auth.User){
	var input clubs.MatchInput
	if !decodeLimit(w,r,&input,64<<10){return}
	match,err:=h.service.CreateMatch(r.Context(),user.ID,r.PathValue("clubID"),input)
	if err!=nil{h.fail(w,r,err);return}
	writeJSON(w,http.StatusCreated,map[string]any{"match":match})
}

func(h *clubHandlers) updateMatch(w http.ResponseWriter,r *http.Request,user auth.User){
	var input clubs.MatchInput
	if !decodeLimit(w,r,&input,64<<10){return}
	match,err:=h.service.UpdateMatch(r.Context(),user.ID,r.PathValue("clubID"),r.PathValue("matchID"),input)
	if err!=nil{h.fail(w,r,err);return}
	writeJSON(w,http.StatusOK,map[string]any{"match":match})
}

func(h *clubHandlers) cancelMatch(w http.ResponseWriter,r *http.Request,user auth.User){
	var input struct{}
	if !decode(w,r,&input){return}
	match,err:=h.service.CancelMatch(r.Context(),user.ID,r.PathValue("clubID"),r.PathValue("matchID"))
	if err!=nil{h.fail(w,r,err);return}
	writeJSON(w,http.StatusOK,map[string]any{"match":match})
}
