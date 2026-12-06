package httpapi

import(
	"html/template"
	"net/http"

	"github.com/manuelsanta06/clubCast/server/internal/auth"
	"github.com/manuelsanta06/clubCast/server/internal/clubs"
	"github.com/manuelsanta06/clubCast/server/internal/config"
)

func(h *clubHandlers) invitationRoutes(router *http.ServeMux){
	router.Handle("GET /v1/clubs/{clubID}/invitations",h.authorized(false,h.invitations))
	router.Handle("POST /v1/clubs/{clubID}/invitations",h.authorized(false,h.createInvitation))
	router.Handle("DELETE /v1/clubs/{clubID}/invitations/{invitationID}",h.authorized(false,h.revokeInvitation))
	router.Handle("DELETE /v1/clubs/{clubID}/broadcasters/{userID}",h.authorized(false,h.removeBroadcaster))
	router.Handle("POST /v1/invitations/preview",h.authorized(false,h.previewInvitation))
	router.Handle("POST /v1/invitations/accept",h.authorized(false,h.acceptInvitation))
}

func(h *clubHandlers) invitations(w http.ResponseWriter,r *http.Request,user auth.User){
	after,limit,ok:=pagination(w,r)
	if !ok{return}
	items,err:=h.service.Invitations(r.Context(),user.ID,r.PathValue("clubID"),after,limit)
	if err!=nil{h.fail(w,r,err);return}
	next:=""
	if len(items)>limit{items=items[:limit];next=items[len(items)-1].ID}
	writeJSON(w,http.StatusOK,map[string]any{"invitations":items,"next_cursor":next})
}

func(h *clubHandlers) createInvitation(w http.ResponseWriter,r *http.Request,user auth.User){
	var input struct{}
	if !decode(w,r,&input){return}
	if h.links.BaseURL==""{writeError(w,http.StatusServiceUnavailable,"invitations_unconfigured");return}
	if err:=h.auth.service.Limit(r.Context(),"invitation-create",user.ID);err!=nil{h.auth.fail(w,r,err);return}
	item,token,err:=h.service.CreateInvitation(r.Context(),user.ID,r.PathValue("clubID"))
	if err!=nil{h.fail(w,r,err);return}
	writeJSON(w,http.StatusCreated,map[string]any{"invitation":item,"url":h.links.BaseURL+"/invite/"+token})
}

func(h *clubHandlers) revokeInvitation(w http.ResponseWriter,r *http.Request,user auth.User){
	if err:=h.service.RevokeInvitation(r.Context(),user.ID,r.PathValue("clubID"),r.PathValue("invitationID"));err!=nil{h.fail(w,r,err);return}
	w.WriteHeader(http.StatusNoContent)
}

func(h *clubHandlers) removeBroadcaster(w http.ResponseWriter,r *http.Request,user auth.User){
	if err:=h.service.RemoveBroadcaster(r.Context(),user.ID,r.PathValue("clubID"),r.PathValue("userID"));err!=nil{h.fail(w,r,err);return}
	w.WriteHeader(http.StatusNoContent)
}

func(h *clubHandlers) invitationToken(w http.ResponseWriter,r *http.Request,user auth.User)(string,bool){
	var input struct{Token string `json:"token"`}
	if !decode(w,r,&input){return "",false}
	if err:=h.auth.service.Limit(r.Context(),"invitation-redeem",user.ID);err!=nil{h.auth.fail(w,r,err);return "",false}
	return input.Token,true
}

func(h *clubHandlers) previewInvitation(w http.ResponseWriter,r *http.Request,user auth.User){
	token,ok:=h.invitationToken(w,r,user)
	if !ok{return}
	item,err:=h.service.PreviewInvitation(r.Context(),user.ID,token)
	if err!=nil{h.fail(w,r,err);return}
	writeJSON(w,http.StatusOK,map[string]any{"invitation":item})
}

func(h *clubHandlers) acceptInvitation(w http.ResponseWriter,r *http.Request,user auth.User){
	token,ok:=h.invitationToken(w,r,user)
	if !ok{return}
	club,err:=h.service.AcceptInvitation(r.Context(),user.ID,token)
	if err!=nil{h.fail(w,r,err);return}
	writeJSON(w,http.StatusOK,map[string]any{"club":club})
}

func invitationPages(router *http.ServeMux,settings config.Invitations){
	router.HandleFunc("GET /.well-known/assetlinks.json",func(w http.ResponseWriter,r *http.Request){
		items:=make([]any,0)
		if len(settings.AndroidFingerprints)>0 && settings.BaseURL!=""{
			items=append(items,map[string]any{"relation":[]string{"delegate_permission/common.handle_all_urls"},
				"target":map[string]any{"namespace":"android_app","package_name":settings.AndroidPackage,
					"sha256_cert_fingerprints":settings.AndroidFingerprints}})
		}
		writeJSON(w,http.StatusOK,items)
	})
	router.HandleFunc("GET /.well-known/apple-app-site-association",func(w http.ResponseWriter,r *http.Request){
		details:=make([]any,0)
		if settings.AppleAppID!="" && settings.BaseURL!=""{
			details=append(details,map[string]any{"appIDs":[]string{settings.AppleAppID},
				"components":[]any{map[string]any{"/":"/invite/*"}}})
		}
		writeJSON(w,http.StatusOK,map[string]any{"applinks":map[string]any{"apps":[]string{},"details":details}})
	})
	router.HandleFunc("GET /invite/{token}",func(w http.ResponseWriter,r *http.Request){
		w.Header().Set("Cache-Control","no-store")
		w.Header().Set("Referrer-Policy","no-referrer")
		w.Header().Set("X-Robots-Tag","noindex, nofollow")
		w.Header().Set("X-Content-Type-Options","nosniff")
		w.Header().Set("Content-Security-Policy","default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'")
		if !clubs.ValidInvitationToken(r.PathValue("token")) || settings.BaseURL==""{http.NotFound(w,r);return}
		w.Header().Set("Content-Type","text/html; charset=utf-8")
		// Opening a link, including previews/crawlers, never consumes it or reveals club data.
		invitationLanding.Execute(w,map[string]string{"URL":settings.BaseURL+"/invite/"+r.PathValue("token"),"Download":settings.DownloadURL})
	})
}

var invitationLanding=template.Must(template.New("invitation").Parse(`<!doctype html>
<html lang="es"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Invitación a clubCast</title><style>
:root{color-scheme:dark}body{font:1rem system-ui;background:#10131d;color:#f5f5f7;max-width:32rem;margin:8vh auto;padding:1.5rem;line-height:1.6}
h1{font-size:2rem}a{color:#bba2ee}input{box-sizing:border-box;width:100%;padding:1rem;font:inherit}
</style><main><h1>Te invitaron a transmitir</h1>
<p>Abrí este enlace desde tu celular con clubCast instalado. La app te pedirá confirmar antes de incorporarte al club.</p>
{{if .Download}}<p><a href="{{.Download}}">Instalar clubCast</a></p>{{else}}<p>Si todavía no tenés la app, pedile el enlace de instalación a quien te invitó.</p>{{end}}
<p>Después de instalarla, volvé a abrir el enlace. También podés copiarlo y usar «Pegar invitación» en Mis clubes.</p>
<label for="invitation">Enlace de invitación</label><input id="invitation" readonly value="{{.URL}}">
<p>Las invitaciones vencen a las 10 horas de crearse y se pueden usar una sola vez.</p></main></html>`))
