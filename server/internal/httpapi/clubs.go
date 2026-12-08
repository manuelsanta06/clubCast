package httpapi

import(
	"context"
	"errors"
	"net/http"
	"strconv"
	"time"

	"github.com/manuelsanta06/clubCast/server/internal/auth"
	"github.com/manuelsanta06/clubCast/server/internal/clubs"
	"github.com/manuelsanta06/clubCast/server/internal/config"
)

type clubHandlers struct{
	auth *authHandlers
	service *clubs.Service
	links config.Invitations
}

type clubAction func(http.ResponseWriter,*http.Request,auth.User)

func(h *clubHandlers) routes(router *http.ServeMux){
	router.Handle("GET /v1/clubs",h.authorized(false,h.mine))
	router.Handle("GET /v1/clubs/{clubID}",h.authorized(false,h.get))
	router.Handle("GET /v1/clubs/{clubID}/members",h.authorized(false,h.members))
	router.Handle("GET /v1/admin/clubs",h.authorized(true,h.all))
	router.Handle("POST /v1/admin/clubs",h.authorized(true,h.create))
	router.Handle("PATCH /v1/admin/clubs/{clubID}",h.authorized(true,h.update))
	router.Handle("PUT /v1/admin/clubs/{clubID}/members/{userID}",h.authorized(true,h.setMember))
	router.Handle("DELETE /v1/admin/clubs/{clubID}/members/{userID}",h.authorized(true,h.removeMember))
	router.Handle("GET /v1/admin/users",h.authorized(true,h.findUsers))
	h.invitationRoutes(router)
	h.preparationRoutes(router)
}

func(h *clubHandlers) authorized(global bool,next clubAction)http.Handler{
	return http.HandlerFunc(func(w http.ResponseWriter,r *http.Request){
		ctx,cancel:=context.WithTimeout(r.Context(),10*time.Second)
		defer cancel()
		r=r.WithContext(ctx)
		session,err:=h.auth.service.Authenticate(ctx,h.auth.requestToken(r))
		if err!=nil{h.auth.fail(w,r,err);return}
		if !session.User.EmailVerified{writeError(w,http.StatusForbidden,"email_not_verified");return}
		if global && !session.User.IsSuperadmin{writeError(w,http.StatusForbidden,"forbidden");return}
		next(w,r,session.User)
	})
}

func pagination(w http.ResponseWriter,r *http.Request)(string,int,bool){
	limit,ok:=pageLimit(w,r)
	if !ok{return "",0,false}
	after:=r.URL.Query().Get("after")
	if after!="" && !clubs.ValidID(after){writeError(w,http.StatusBadRequest,"invalid_cursor");return "",0,false}
	return after,limit,true
}

func pageLimit(w http.ResponseWriter,r *http.Request)(int,bool){
	limit:=50
	if value:=r.URL.Query().Get("limit");value!=""{
		parsed,err:=strconv.Atoi(value)
		if err!=nil || parsed<1 || parsed>100{writeError(w,http.StatusBadRequest,"invalid_page");return 0,false}
		limit=parsed
	}
	return limit,true
}

func(h *clubHandlers) list(w http.ResponseWriter,r *http.Request,user auth.User,all bool){
	after,limit,ok:=pagination(w,r)
	if !ok{return}
	items,err:=h.service.List(r.Context(),user.ID,all,after,limit)
	if err!=nil{h.fail(w,r,err);return}
	next:=""
	if len(items)>limit{items=items[:limit];next=items[len(items)-1].ID}
	writeJSON(w,http.StatusOK,map[string]any{"clubs":items,"next_cursor":next})
}

func(h *clubHandlers) mine(w http.ResponseWriter,r *http.Request,user auth.User){h.list(w,r,user,false)}
func(h *clubHandlers) all(w http.ResponseWriter,r *http.Request,user auth.User){h.list(w,r,user,true)}

func(h *clubHandlers) get(w http.ResponseWriter,r *http.Request,user auth.User){
	club,err:=h.service.Get(r.Context(),user.ID,r.PathValue("clubID"))
	if err!=nil{h.fail(w,r,err);return}
	writeJSON(w,http.StatusOK,map[string]any{"club":club})
}

func(h *clubHandlers) create(w http.ResponseWriter,r *http.Request,user auth.User){
	var input struct{Name string `json:"name"`;AdminID string `json:"admin_user_id"`}
	if !decode(w,r,&input){return}
	club,err:=h.service.Create(r.Context(),user.ID,input.Name,input.AdminID)
	if err!=nil{h.fail(w,r,err);return}
	writeJSON(w,http.StatusCreated,map[string]any{"club":club})
}

func(h *clubHandlers) update(w http.ResponseWriter,r *http.Request,user auth.User){
	var input struct{Name *string `json:"name"`;IsActive *bool `json:"is_active"`}
	if !decode(w,r,&input){return}
	club,err:=h.service.Update(r.Context(),user.ID,r.PathValue("clubID"),clubs.Update{Name:input.Name,IsActive:input.IsActive})
	if err!=nil{h.fail(w,r,err);return}
	writeJSON(w,http.StatusOK,map[string]any{"club":club})
}

func(h *clubHandlers) members(w http.ResponseWriter,r *http.Request,user auth.User){
	after,limit,ok:=pagination(w,r)
	if !ok{return}
	members,err:=h.service.Members(r.Context(),user.ID,r.PathValue("clubID"),after,limit)
	if err!=nil{h.fail(w,r,err);return}
	next:=""
	if len(members)>limit{members=members[:limit];next=members[len(members)-1].UserID}
	writeJSON(w,http.StatusOK,map[string]any{"members":members,"next_cursor":next})
}

func(h *clubHandlers) setMember(w http.ResponseWriter,r *http.Request,user auth.User){
	var input struct{IsAdmin *bool `json:"is_admin"`;CanBroadcast *bool `json:"can_broadcast"`}
	if !decode(w,r,&input){return}
	if input.IsAdmin==nil || input.CanBroadcast==nil{writeError(w,http.StatusBadRequest,"invalid_permissions");return}
	member,err:=h.service.SetMember(r.Context(),user.ID,r.PathValue("clubID"),r.PathValue("userID"),
		clubs.Permissions{IsAdmin:*input.IsAdmin,CanBroadcast:*input.CanBroadcast})
	if err!=nil{h.fail(w,r,err);return}
	writeJSON(w,http.StatusOK,map[string]any{"member":member})
}

func(h *clubHandlers) removeMember(w http.ResponseWriter,r *http.Request,user auth.User){
	if err:=h.service.RemoveMember(r.Context(),user.ID,r.PathValue("clubID"),r.PathValue("userID"));err!=nil{
		h.fail(w,r,err);return
	}
	w.WriteHeader(http.StatusNoContent)
}

func(h *clubHandlers) findUsers(w http.ResponseWriter,r *http.Request,user auth.User){
	users,err:=h.service.FindUsers(r.Context(),user.ID,r.URL.Query().Get("email"))
	if err!=nil{h.fail(w,r,err);return}
	writeJSON(w,http.StatusOK,map[string]any{"users":users})
}

func(h *clubHandlers) fail(w http.ResponseWriter,r *http.Request,err error){
	var problem *clubs.Error
	if !errors.As(err,&problem){
		h.auth.logger.Error("club operation failed","operation",r.Pattern)
		writeError(w,http.StatusInternalServerError,"internal_error")
		return
	}
	status:=http.StatusBadRequest
	switch problem.Code{
	case "unauthorized":status=http.StatusUnauthorized
	case "forbidden","email_not_verified":status=http.StatusForbidden
	case "club_not_found","member_not_found","user_not_found","invitation_not_found","team_not_found","match_not_found","badge_not_found":status=http.StatusNotFound
	case "last_club_admin","user_not_eligible","invitation_used","club_inactive","invitation_limit","team_inactive","invalid_match_state":status=http.StatusConflict
	case "invitation_expired","invitation_revoked":status=http.StatusGone
	case "badge_too_large":status=http.StatusRequestEntityTooLarge
	}
	writeError(w,status,problem.Code)
}
