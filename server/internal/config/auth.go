package config

import(
	"encoding/base64"
	"errors"
	"net"
	"net/mail"
	"net/netip"
	"net/url"
	"os"
	"strconv"
	"strings"
)

type Auth struct{
	CodeSecret []byte
	CookieSecure bool
	WebOrigins []string
	TrustedProxies []netip.Prefix
}

type SMTP struct{
	Host string
	Port int
	From string
	Username string
	Password string
	TLS string
}

func LoadAuth()(Auth,error){
	settings:=Auth{}
	var err error
	settings.CodeSecret,err=base64.StdEncoding.DecodeString(os.Getenv("AUTH_CODE_SECRET"))
	if err!=nil || len(settings.CodeSecret)<32{
		return settings,errors.New("AUTH_CODE_SECRET must be base64-encoded with at least 32 random bytes")
	}
	settings.CookieSecure,err=strconv.ParseBool(value("COOKIE_SECURE","true"))
	if err!=nil{return settings,errors.New("COOKIE_SECURE must be true or false")}
	for _,origin:=range strings.Split(os.Getenv("WEB_ORIGINS"),","){
		origin=strings.TrimSpace(origin)
		if origin==""{continue}
		parsed,err:=url.Parse(origin)
		if err!=nil || parsed.Host=="" || parsed.User!=nil || parsed.Path!="" || parsed.RawQuery!="" || parsed.Fragment!="" ||
			(parsed.Scheme!="https" && !(parsed.Scheme=="http" && loopback(parsed.Hostname()))){
			return settings,errors.New("WEB_ORIGINS must contain HTTPS origins or local HTTP origins, without paths")
		}
		settings.WebOrigins=append(settings.WebOrigins,origin)
	}
	for _,entry:=range strings.Split(os.Getenv("TRUSTED_PROXIES"),","){
		entry=strings.TrimSpace(entry)
		if entry==""{continue}
		prefix,err:=netip.ParsePrefix(entry)
		if err!=nil{return settings,errors.New("TRUSTED_PROXIES must contain IP ranges in CIDR notation")}
		settings.TrustedProxies=append(settings.TrustedProxies,prefix)
	}
	return settings,nil
}

func LoadSMTP()(SMTP,error){
	settings:=SMTP{
		Host:strings.TrimSpace(os.Getenv("SMTP_HOST")),
		From:strings.TrimSpace(os.Getenv("SMTP_FROM")),
		Username:os.Getenv("SMTP_USERNAME"),Password:os.Getenv("SMTP_PASSWORD"),
		TLS:value("SMTP_TLS","starttls"),
	}
	var err error
	settings.Port,err=strconv.Atoi(value("SMTP_PORT","587"))
	if err!=nil || settings.Port<1 || settings.Port>65535{return settings,errors.New("SMTP_PORT must be between 1 and 65535")}
	if settings.Host==""{return settings,errors.New("SMTP_HOST is required")}
	if _,err:=mail.ParseAddress(settings.From);err!=nil{return settings,errors.New("SMTP_FROM must be a valid sender address")}
	if (settings.Username=="")!=(settings.Password==""){return settings,errors.New("SMTP_USERNAME and SMTP_PASSWORD must be set together")}
	if settings.TLS!="starttls" && settings.TLS!="tls" && settings.TLS!="none"{
		return settings,errors.New("SMTP_TLS must be starttls, tls or none")
	}
	if settings.TLS=="none" && (!loopback(settings.Host) || settings.Username!=""){
		return settings,errors.New("SMTP_TLS=none is only allowed for a local server without authentication")
	}
	return settings,nil
}

func loopback(host string)bool{
	if host=="localhost"{return true}
	ip:=net.ParseIP(host)
	return ip!=nil && ip.IsLoopback()
}
