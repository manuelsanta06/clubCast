package main

import(
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/manuelsanta06/clubCast/server/internal/config"
	"github.com/manuelsanta06/clubCast/server/internal/database"
	"github.com/manuelsanta06/clubCast/server/internal/httpapi"
)

func main(){
	slog.SetDefault(slog.New(slog.NewJSONHandler(os.Stdout,nil)))
	if err:=run();err!=nil{
		slog.Error("server failed","error",err)
		os.Exit(1)
	}
}

func run()error{
	settings,err:=config.Load()
	if err!=nil{return err}
	slog.SetDefault(slog.New(slog.NewJSONHandler(os.Stdout,&slog.HandlerOptions{
		Level:settings.LogLevel,
	})))

	ctx,stop:=signal.NotifyContext(context.Background(),os.Interrupt,syscall.SIGTERM)
	defer stop()
	pool,err:=database.Open(ctx,settings.DatabaseURL,settings.DatabaseMaxConnections)
	if err!=nil{
		if ctx.Err()!=nil{return nil}
		return err
	}
	defer pool.Close()
	slog.Info("postgres connected")

	server:=httpapi.New(settings.HTTPAddress,pool,slog.Default())
	serverErrors:=make(chan error,1)
	go func(){
		slog.Info("http server starting","address",settings.HTTPAddress)
		serverErrors<-server.ListenAndServe()
	}()

	select{
	case err:=<-serverErrors:
		if errors.Is(err,http.ErrServerClosed){return nil}
		return fmt.Errorf("http server: %w",err)
	case <-ctx.Done():
		// Restore the default signal behavior so a second signal can force exit.
		stop()
	}

	slog.Info("server shutting down")
	shutdownContext,cancel:=context.WithTimeout(context.Background(),10*time.Second)
	defer cancel()
	if err:=server.Shutdown(shutdownContext);err!=nil{
		server.Close()
		return fmt.Errorf("http shutdown: %w",err)
	}
	if err:=<-serverErrors;err!=nil && !errors.Is(err,http.ErrServerClosed){
		return fmt.Errorf("http server: %w",err)
	}
	slog.Info("server stopped")
	return nil
}
