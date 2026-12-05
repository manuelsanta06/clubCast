package main

import(
	"context"
	"flag"
	"fmt"
	"log/slog"
	"os"
	"time"

	"github.com/manuelsanta06/clubCast/server/internal/admin"
	"github.com/manuelsanta06/clubCast/server/internal/config"
	"github.com/manuelsanta06/clubCast/server/internal/database"
)

func main(){
	if err:=run();err!=nil{slog.Error("administrative command failed","error",err);os.Exit(1)}
}

func run()error{
	if len(os.Args)<2 || os.Args[1]!="promote"{
		return fmt.Errorf("usage: admin promote --user-id UUID | --email EMAIL --auth-method password|google")
	}
	flags:=flag.NewFlagSet("promote",flag.ContinueOnError)
	id:=flags.String("user-id","","exact account ID")
	email:=flags.String("email","","exact account email")
	method:=flags.String("auth-method","","password or google; required with email")
	if err:=flags.Parse(os.Args[2:]);err!=nil{return err}
	if flags.NArg()!=0{return fmt.Errorf("unexpected positional arguments")}
	if (*id=="")==(*email==""){return fmt.Errorf("supply exactly one of --user-id or --email")}
	if *id!="" && *method!=""{return fmt.Errorf("--auth-method is only used with --email")}
	url,connections,err:=config.Database()
	if err!=nil{return err}
	ctx,cancel:=context.WithTimeout(context.Background(),15*time.Second)
	defer cancel()
	pool,err:=database.Open(ctx,url,connections)
	if err!=nil{return err}
	defer pool.Close()
	account,err:=admin.Resolve(ctx,pool,*id,*email,*method)
	if err!=nil{return err}
	changed,err:=admin.Promote(ctx,pool,account)
	if err!=nil{return err}
	if changed{
		slog.Info("account promoted to superadministrator; sign in again","user_id",account)
	}else{
		slog.Info("account is already a superadministrator","user_id",account)
	}
	return nil
}
