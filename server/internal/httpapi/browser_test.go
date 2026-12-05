package httpapi

import(
	"net/http"
	"net/http/httptest"
	"testing"
	"strings"

	"github.com/manuelsanta06/clubCast/server/internal/auth"
	"github.com/manuelsanta06/clubCast/server/internal/config"
)

func TestBrowserProtection(t *testing.T){
	called:=false
	handler,err:=browserProtection(config.Auth{WebOrigins:[]string{"https://app.example.test"}},
		http.HandlerFunc(func(w http.ResponseWriter,r *http.Request){called=true;w.WriteHeader(http.StatusNoContent)}))
	if err!=nil{t.Fatal(err)}
	request:=httptest.NewRequest(http.MethodPost,"https://api.example.test/v1/auth/logout",nil)
	request.Header.Set("Origin","https://untrusted.example.test")
	response:=httptest.NewRecorder()
	handler.ServeHTTP(response,request)
	if response.Code!=http.StatusForbidden || called{t.Fatal("cross-origin mutation reached the handler")}
	request.Header.Set("Origin","https://app.example.test")
	response=httptest.NewRecorder()
	handler.ServeHTTP(response,request)
	if response.Code!=http.StatusNoContent || !called || response.Header().Get("Access-Control-Allow-Origin")!="https://app.example.test"{
		t.Fatal("explicitly trusted web origin was rejected")
	}
	cookies:=&authHandlers{settings:config.Auth{CookieSecure:true}}
	response=httptest.NewRecorder()
	cookies.signedIn(response,auth.Login{Token:"private-session-token"},"cookie")
	cookie:=response.Result().Cookies()[0]
	if cookie.Name!="__Host-clubcast_session" || !cookie.HttpOnly || !cookie.Secure || cookie.Path!="/" || cookie.Domain!=""{
		t.Fatal("production session cookie lost its host-only security settings")
	}
	if strings.Contains(response.Body.String(),"private-session-token"){t.Fatal("cookie mode exposed its token in JSON")}
}
