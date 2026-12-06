package httpapi

import(
	"context"
	"encoding/json"
	"log/slog"
	"net/http"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/manuelsanta06/clubCast/server/internal/auth"
	"github.com/manuelsanta06/clubCast/server/internal/clubs"
	"github.com/manuelsanta06/clubCast/server/internal/config"
)

func New(address string,pool *pgxpool.Pool,service *auth.Service,clubService *clubs.Service,settings config.Auth,logger *slog.Logger,links ...config.Invitations)(*http.Server,error){
	router:=http.NewServeMux()
	accounts:=&authHandlers{service:service,settings:settings,logger:logger}
	accounts.routes(router)
	invitationSettings:=config.Invitations{}
	if len(links)>0{invitationSettings=links[0]}
	(&clubHandlers{auth:accounts,service:clubService,links:invitationSettings}).routes(router)
	invitationPages(router,invitationSettings)
	router.HandleFunc("GET /health/live",func(w http.ResponseWriter,r *http.Request){
		writeStatus(w,http.StatusOK,"ok")
	})
	router.HandleFunc("GET /health/ready",func(w http.ResponseWriter,r *http.Request){
		ctx,cancel:=context.WithTimeout(r.Context(),2*time.Second)
		defer cancel()
		if err:=pool.Ping(ctx);err!=nil{
			writeStatus(w,http.StatusServiceUnavailable,"database_unavailable")
			return
		}
		writeStatus(w,http.StatusOK,"ok")
	})
	handler,err:=browserProtection(settings,router)
	if err!=nil{return nil,err}
	return &http.Server{
		Addr:address,
		Handler:handler,
		ReadHeaderTimeout:5*time.Second,
		ReadTimeout:15*time.Second,
		WriteTimeout:30*time.Second,
		IdleTimeout:60*time.Second,
		MaxHeaderBytes:1<<20,
		ErrorLog:slog.NewLogLogger(logger.Handler(),slog.LevelError),
	},nil
}

func writeStatus(w http.ResponseWriter,status int,message string){
	w.Header().Set("Content-Type","application/json; charset=utf-8")
	w.Header().Set("Cache-Control","no-store")
	w.WriteHeader(status)
	json.NewEncoder(w).Encode(struct{Status string `json:"status"`}{Status:message})
}
