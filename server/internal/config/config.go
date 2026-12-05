package config

import(
	"errors"
	"log/slog"
	"net"
	"os"
	"strconv"
	"strings"
)

type Config struct{
	HTTPAddress string
	DatabaseURL string
	DatabaseMaxConnections int32
	LogLevel slog.Level
}

func Load()(Config,error){
	settings:=Config{
		HTTPAddress:value("HTTP_ADDR","127.0.0.1:8080"),
	}
	var err error
	settings.DatabaseURL,settings.DatabaseMaxConnections,err=Database()
	if err!=nil{return Config{},err}
	_,port,err:=net.SplitHostPort(settings.HTTPAddress)
	if err!=nil{
		return Config{},errors.New("HTTP_ADDR must contain a host and port")
	}
	portNumber,err:=strconv.Atoi(port)
	if err!=nil || portNumber<1 || portNumber>65535{
		return Config{},errors.New("HTTP_ADDR must use a port between 1 and 65535")
	}
	if err:=settings.LogLevel.UnmarshalText([]byte(value("LOG_LEVEL","INFO")));err!=nil{
		return Config{},errors.New("LOG_LEVEL must be DEBUG, INFO, WARN or ERROR")
	}
	return settings,nil
}

func Database()(string,int32,error){
	url:=strings.TrimSpace(os.Getenv("DATABASE_URL"))
	if url==""{return "",0,errors.New("DATABASE_URL is required")}
	connections,err:=strconv.ParseInt(value("DATABASE_MAX_CONNECTIONS","10"),10,32)
	if err!=nil || connections<1{
		return "",0,errors.New("DATABASE_MAX_CONNECTIONS must be a positive 32-bit integer")
	}
	return url,int32(connections),nil
}

func value(name string,fallback string)string{
	if result:=strings.TrimSpace(os.Getenv(name));result!=""{return result}
	return fallback
}
