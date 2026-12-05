package main

import(
	"context"
	"fmt"
	"log/slog"
	"os"
	"time"

	"github.com/jackc/pgx/v5/stdlib"
	"github.com/pressly/goose/v3"
	"github.com/manuelsanta06/clubCast/server/internal/config"
	"github.com/manuelsanta06/clubCast/server/internal/database"
	"github.com/manuelsanta06/clubCast/server/migrations"
)

func main(){
	if err:=run();err!=nil{
		slog.Error("migration failed","error",err)
		os.Exit(1)
	}
}

func run()error{
	if len(os.Args)!=2{return fmt.Errorf("usage: go run ./cmd/migrate up|down|status")}
	url,connections,err:=config.Database()
	if err!=nil{return err}
	ctx,cancel:=context.WithTimeout(context.Background(),2*time.Minute)
	defer cancel()
	pool,err:=database.Open(ctx,url,connections)
	if err!=nil{return err}
	defer pool.Close()
	db:=stdlib.OpenDBFromPool(pool)
	defer db.Close()
	provider,err:=goose.NewProvider(goose.DialectPostgres,db,migrations.Files)
	if err!=nil{return err}
	switch os.Args[1]{
	case "up":
		_,err=provider.Up(ctx)
	case "down":
		_,err=provider.Down(ctx)
	case "status":
		var status []*goose.MigrationStatus
		status,err=provider.Status(ctx)
		if err==nil{
			for _,migration:=range status{fmt.Printf("%s: %s\n",migration.Source.Path,migration.State)}
		}
	default:
		return fmt.Errorf("unknown migration command; use up, down or status")
	}
	return err
}
