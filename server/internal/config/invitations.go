package config

import(
	"errors"
	"net/url"
	"os"
	"regexp"
	"strings"
)

type Invitations struct{
	BaseURL string
	AndroidPackage string
	AndroidFingerprints []string
	AppleAppID string
	DownloadURL string
}

func LoadInvitations()(Invitations,error){
	settings:=Invitations{
		BaseURL:strings.TrimRight(strings.TrimSpace(os.Getenv("INVITATION_BASE_URL")),"/"),
		AndroidPackage:value("ANDROID_APP_ID","com.example.app"),
		AppleAppID:strings.TrimSpace(os.Getenv("APPLE_APP_ID")),
		DownloadURL:strings.TrimSpace(os.Getenv("APP_DOWNLOAD_URL")),
	}
	for _,entry:=range []struct{name,value string}{{"INVITATION_BASE_URL",settings.BaseURL},{"APP_DOWNLOAD_URL",settings.DownloadURL}}{
		if entry.value==""{continue}
		parsed,err:=url.Parse(entry.value)
		if err!=nil || parsed.Scheme!="https" || parsed.Hostname()=="" || parsed.User!=nil || parsed.Fragment!="" ||
			(entry.name=="INVITATION_BASE_URL" && (parsed.Path!="" || parsed.RawQuery!="")){
			return settings,errors.New(entry.name+" must be an HTTPS URL; INVITATION_BASE_URL must have no path")
		}
	}
	if !regexp.MustCompile(`^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$`).MatchString(settings.AndroidPackage){
		return settings,errors.New("ANDROID_APP_ID must be an Android application ID")
	}
	if settings.AppleAppID!="" && !regexp.MustCompile(`^[A-Z0-9]{10}\.[A-Za-z0-9.-]+$`).MatchString(settings.AppleAppID){
		return settings,errors.New("APPLE_APP_ID must contain the Apple team ID and bundle ID")
	}
	for _,fingerprint:=range strings.Split(os.Getenv("ANDROID_SHA256_FINGERPRINTS"),","){
		fingerprint=strings.ToUpper(strings.TrimSpace(fingerprint))
		if fingerprint==""{continue}
		if !regexp.MustCompile(`^([0-9A-F]{2}:){31}[0-9A-F]{2}$`).MatchString(fingerprint){
			return settings,errors.New("ANDROID_SHA256_FINGERPRINTS must contain comma-separated SHA-256 certificate fingerprints")
		}
		settings.AndroidFingerprints=append(settings.AndroidFingerprints,fingerprint)
	}
	return settings,nil
}
