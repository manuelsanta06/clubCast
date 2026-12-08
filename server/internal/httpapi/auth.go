package httpapi

import(
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"mime"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/manuelsanta06/clubCast/server/internal/auth"
	"github.com/manuelsanta06/clubCast/server/internal/config"
)

const sessionCookie="clubcast_session"

type authHandlers struct{
	service *auth.Service
	settings config.Auth
	logger *slog.Logger
}

func(h *authHandlers) routes(router *http.ServeMux){
	router.Handle("POST /v1/auth/register",h.limited("register",h.register))
	router.Handle("POST /v1/auth/login",h.limited("login",h.login))
	router.Handle("POST /v1/auth/verification/confirm",h.limited("verify",h.verify))
	router.Handle("POST /v1/auth/verification/resend",h.limited("resend",h.resend))
	router.Handle("POST /v1/auth/verification/request",h.limited("request",h.requestVerification))
	router.HandleFunc("POST /v1/auth/logout",h.logout)
	router.HandleFunc("GET /v1/me",h.me)
}

func(h *authHandlers) limited(operation string,next http.HandlerFunc)http.Handler{
	return http.HandlerFunc(func(w http.ResponseWriter,r *http.Request){
		ctx,cancel:=context.WithTimeout(r.Context(),15*time.Second)
		defer cancel()
		r=r.WithContext(ctx)
		if err:=h.service.Limit(ctx,operation,clientIP(r,h.settings.TrustedProxies));err!=nil{
			h.fail(w,r,err)
			return
		}
		next(w,r)
	})
}

func(h *authHandlers) register(w http.ResponseWriter,r *http.Request){
	var input struct{Email string `json:"email"`;Password string `json:"password"`;DisplayName string `json:"display_name"`}
	if !decode(w,r,&input){return}
	verification,err:=h.service.Register(r.Context(),input.Email,input.Password,input.DisplayName)
	if err!=nil{h.fail(w,r,err);return}
	writeJSON(w,http.StatusAccepted,map[string]any{"verification":verification})
}

func(h *authHandlers) login(w http.ResponseWriter,r *http.Request){
	var input struct{
		Email string `json:"email"`
		Password string `json:"password"`
		SessionMode string `json:"session_mode"`
		ClientName string `json:"client_name"`
	}
	if !decode(w,r,&input) || !validMode(w,input.SessionMode){return}
	result,err:=h.service.Login(r.Context(),input.Email,input.Password,input.ClientName)
	if err!=nil{h.fail(w,r,err);return}
	h.signedIn(w,result,input.SessionMode)
}

func(h *authHandlers) verify(w http.ResponseWriter,r *http.Request){
	var input struct{
		ID string `json:"verification_id"`
		Code string `json:"code"`
		SessionMode string `json:"session_mode"`
		ClientName string `json:"client_name"`
	}
	if !decode(w,r,&input) || !validMode(w,input.SessionMode){return}
	result,err:=h.service.Verify(r.Context(),input.ID,input.Code,input.ClientName)
	if err!=nil{h.fail(w,r,err);return}
	h.signedIn(w,result,input.SessionMode)
}

func(h *authHandlers) resend(w http.ResponseWriter,r *http.Request){
	var input struct{ID string `json:"verification_id"`}
	if !decode(w,r,&input){return}
	if err:=h.service.Resend(r.Context(),input.ID);err!=nil{h.fail(w,r,err);return}
	writeJSON(w,http.StatusAccepted,map[string]string{"status":"accepted"})
}

func(h *authHandlers) requestVerification(w http.ResponseWriter,r *http.Request){
	session,err:=h.service.Authenticate(r.Context(),h.requestToken(r))
	if err!=nil{h.fail(w,r,err);return}
	verification,err:=h.service.RequestVerification(r.Context(),session)
	if err!=nil{h.fail(w,r,err);return}
	writeJSON(w,http.StatusAccepted,map[string]any{"verification":verification})
}

func(h *authHandlers) me(w http.ResponseWriter,r *http.Request){
	ctx,cancel:=context.WithTimeout(r.Context(),5*time.Second)
	defer cancel()
	session,err:=h.service.Authenticate(ctx,h.requestToken(r))
	if err!=nil{h.fail(w,r,err);return}
	writeJSON(w,http.StatusOK,map[string]any{"user":session.User,"expires_at":session.ExpiresAt})
}

func(h *authHandlers) logout(w http.ResponseWriter,r *http.Request){
	ctx,cancel:=context.WithTimeout(r.Context(),5*time.Second)
	defer cancel()
	if err:=h.service.Logout(ctx,h.requestToken(r));err!=nil{h.fail(w,r,err);return}
	http.SetCookie(w,&http.Cookie{Name:h.cookieName(),Value:"",Path:"/",HttpOnly:true,
		Secure:h.settings.CookieSecure,SameSite:http.SameSiteLaxMode,MaxAge:-1,Expires:time.Unix(1,0)})
	w.WriteHeader(http.StatusNoContent)
}

func(h *authHandlers) signedIn(w http.ResponseWriter,result auth.Login,mode string){
	if mode=="cookie"{
		http.SetCookie(w,&http.Cookie{Name:h.cookieName(),Value:result.Token,Path:"/",HttpOnly:true,
			Secure:h.settings.CookieSecure,SameSite:http.SameSiteLaxMode,
			Expires:result.ExpiresAt,MaxAge:int(auth.SessionTTL.Seconds())})
		result.Token=""
	}
	writeJSON(w,http.StatusOK,result)
}

func(h *authHandlers) cookieName()string{
	if h.settings.CookieSecure{return "__Host-"+sessionCookie}
	return sessionCookie
}

func validMode(w http.ResponseWriter,mode string)bool{
	if mode=="" || mode=="bearer" || mode=="cookie"{return true}
	writeError(w,http.StatusBadRequest,"invalid_session_mode")
	return false
}

func(h *authHandlers) requestToken(r *http.Request)string{
	if header:=r.Header.Get("Authorization");header!=""{
		parts:=strings.Fields(header)
		if len(parts)==2 && strings.EqualFold(parts[0],"Bearer"){return parts[1]}
		return ""
	}
	if cookie,err:=r.Cookie(h.cookieName());err==nil{return cookie.Value}
	return ""
}

func decode(w http.ResponseWriter,r *http.Request,target any)bool{
	return decodeLimit(w,r,target,8192)
}

func decodeLimit(w http.ResponseWriter,r *http.Request,target any,maximum int64)bool{
	contentType,_,err:=mime.ParseMediaType(r.Header.Get("Content-Type"))
	if err!=nil || contentType!="application/json"{
		writeError(w,http.StatusUnsupportedMediaType,"json_required")
		return false
	}
	r.Body=http.MaxBytesReader(w,r.Body,maximum)
	decoder:=json.NewDecoder(r.Body)
	decoder.DisallowUnknownFields()
	if err:=decoder.Decode(target);err!=nil{
		var tooLarge *http.MaxBytesError
		if errors.As(err,&tooLarge){writeError(w,http.StatusRequestEntityTooLarge,"request_too_large")}else{
			writeError(w,http.StatusBadRequest,"invalid_json")
		}
		return false
	}
	if err:=decoder.Decode(new(any));!errors.Is(err,io.EOF){
		var tooLarge *http.MaxBytesError
		if errors.As(err,&tooLarge){writeError(w,http.StatusRequestEntityTooLarge,"request_too_large")}else{
			writeError(w,http.StatusBadRequest,"invalid_json")
		}
		return false
	}
	return true
}

func(h *authHandlers) fail(w http.ResponseWriter,r *http.Request,err error){
	var problem *auth.Error
	if !errors.As(err,&problem){
		h.logger.Error("authentication operation failed","operation",r.Pattern)
		writeError(w,http.StatusInternalServerError,"internal_error")
		return
	}
	status:=http.StatusBadRequest
	switch problem.Code{
	case "invalid_credentials","unauthorized":status=http.StatusUnauthorized
	case "email_already_verified":status=http.StatusConflict
	case "rate_limited":
		status=http.StatusTooManyRequests
		w.Header().Set("Retry-After",strconv.Itoa(problem.RetryAfter))
	}
	writeError(w,status,problem.Code)
}

func writeJSON(w http.ResponseWriter,status int,value any){
	w.Header().Set("Content-Type","application/json; charset=utf-8")
	w.Header().Set("Cache-Control","no-store")
	w.Header().Set("X-Content-Type-Options","nosniff")
	w.WriteHeader(status)
	json.NewEncoder(w).Encode(value)
}

func writeError(w http.ResponseWriter,status int,code string){
	writeJSON(w,status,map[string]any{"error":map[string]string{"code":code}})
}
