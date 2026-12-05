package mailer

import(
	"bytes"
	"context"
	"crypto/tls"
	"embed"
	"text/template"
	"time"

	mail "github.com/wneessen/go-mail"
	"github.com/manuelsanta06/clubCast/server/internal/config"
)

//go:embed templates/es/*.txt
var templates embed.FS

type SMTP struct{
	settings config.SMTP
	template *template.Template
}

func New(settings config.SMTP)(*SMTP,error){
	parsed,err:=template.ParseFS(templates,"templates/es/*.txt")
	if err!=nil{return nil,err}
	return &SMTP{settings:settings,template:parsed},nil
}

func(s *SMTP) SendVerification(ctx context.Context,email string,code string,minutes int)error{
	options:=[]mail.Option{
		mail.WithTimeout(5*time.Second),
		mail.WithTLSConfig(&tls.Config{MinVersion:tls.VersionTLS12,ServerName:s.settings.Host}),
	}
	switch s.settings.TLS{
	case "tls": options=append(options,mail.WithSSL())
	case "none": options=append(options,mail.WithTLSPolicy(mail.NoTLS))
	default: options=append(options,mail.WithTLSPolicy(mail.TLSMandatory))
	}
	if s.settings.Username!=""{
		options=append(options,mail.WithSMTPAuth(mail.SMTPAuthPlain),
			mail.WithUsername(s.settings.Username),mail.WithPassword(s.settings.Password))
	}
	options=append(options,mail.WithPort(s.settings.Port))
	// A separate connection per delivery avoids sharing mutable SMTP state.
	client,err:=mail.NewClient(s.settings.Host,options...)
	if err!=nil{return err}
	message:=mail.NewMsg()
	if err:=message.From(s.settings.From);err!=nil{return err}
	if err:=message.To(email);err!=nil{return err}
	data:=struct{Code string;Minutes int}{Code:code,Minutes:minutes}
	var subject,body bytes.Buffer
	if err:=s.template.ExecuteTemplate(&subject,"subject",data);err!=nil{return err}
	if err:=s.template.ExecuteTemplate(&body,"body",data);err!=nil{return err}
	message.Subject(subject.String())
	message.SetBodyString(mail.TypeTextPlain,body.String())
	return client.DialAndSendWithContext(ctx,message)
}
