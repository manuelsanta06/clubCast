package database

import(
	"context"
	"errors"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
)

func Open(ctx context.Context,url string,maxConnections int32)(*pgxpool.Pool,error){
	settings,err:=pgxpool.ParseConfig(url)
	if err!=nil{
		// Driver parse errors can contain the original URL, including its password.
		return nil,errors.New("DATABASE_URL is not a valid PostgreSQL connection string")
	}
	settings.MaxConns=maxConnections
	settings.ConnConfig.ConnectTimeout=5*time.Second
	settings.ConnConfig.RuntimeParams["application_name"]="clubcast-server"
	pool,err:=pgxpool.NewWithConfig(ctx,settings)
	if err!=nil{return nil,errors.New("could not create the PostgreSQL pool")}

	startupContext,cancel:=context.WithTimeout(ctx,5*time.Second)
	defer cancel()
	if err:=pool.Ping(startupContext);err!=nil{
		pool.Close()
		return nil,errors.New("could not connect to PostgreSQL; check DATABASE_URL and database availability")
	}
	var superuser bool
	if err:=pool.QueryRow(startupContext,
		"SELECT rolsuper FROM pg_roles WHERE rolname=current_user").Scan(&superuser);err!=nil{
		pool.Close()
		return nil,errors.New("could not check PostgreSQL application role")
	}
	if superuser{
		pool.Close()
		return nil,errors.New("DATABASE_URL must use an application role without superuser privileges")
	}
	return pool,nil
}
