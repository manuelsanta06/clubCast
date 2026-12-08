package httpapi

import(
	"net"
	"net/http"
	"net/netip"
	"strings"

	"github.com/manuelsanta06/clubCast/server/internal/config"
)

func browserProtection(settings config.Auth,next http.Handler)(http.Handler,error){
	protection:=http.NewCrossOriginProtection()
	allowed:=make(map[string]bool)
	for _,origin:=range settings.WebOrigins{
		if err:=protection.AddTrustedOrigin(origin);err!=nil{return nil,err}
		allowed[origin]=true
	}
	protection.SetDenyHandler(http.HandlerFunc(func(w http.ResponseWriter,r *http.Request){
		writeError(w,http.StatusForbidden,"cross_origin_denied")
	}))
	protected:=protection.Handler(next)
	return http.HandlerFunc(func(w http.ResponseWriter,r *http.Request){
		origin:=r.Header.Get("Origin")
		if allowed[origin]{
			w.Header().Set("Access-Control-Allow-Origin",origin)
			w.Header().Set("Access-Control-Allow-Credentials","true")
			w.Header().Set("Access-Control-Expose-Headers","ETag")
			w.Header().Add("Vary","Origin")
			if r.Method==http.MethodOptions && r.Header.Get("Access-Control-Request-Method")!=""{
				w.Header().Set("Access-Control-Allow-Methods","GET, POST, PUT, PATCH, DELETE, OPTIONS")
				w.Header().Set("Access-Control-Allow-Headers","Content-Type, Authorization, If-None-Match")
				w.Header().Set("Access-Control-Max-Age","600")
				w.WriteHeader(http.StatusNoContent)
				return
			}
		}
		protected.ServeHTTP(w,r)
	}),nil
}

func clientIP(r *http.Request,trusted []netip.Prefix)string{
	host,_,err:=net.SplitHostPort(r.RemoteAddr)
	if err!=nil{return "unknown"}
	peer,err:=netip.ParseAddr(host)
	if err!=nil{return "unknown"}
	peer=peer.Unmap()
	isTrusted:=func(ip netip.Addr)bool{
		for _,prefix:=range trusted{if prefix.Contains(ip){return true}}
		return false
	}
	if !isTrusted(peer){return peer.String()}
	header:=r.Header.Get("X-Forwarded-For")
	if len(header)>2048{return peer.String()}
	addresses:=strings.Split(header,",")
	if len(addresses)>20{return peer.String()}
	for index:=len(addresses)-1;index>=0;index--{
		if !isTrusted(peer){break}
		next,err:=netip.ParseAddr(strings.TrimSpace(addresses[index]))
		if err!=nil{return peer.String()}
		peer=next.Unmap()
	}
	return peer.String()
}
