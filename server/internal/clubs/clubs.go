package clubs

import(
	"context"
	"errors"
	"fmt"
	"log/slog"
	"time"
	"unicode"
	"unicode/utf8"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"
)

type Service struct{
	pool *pgxpool.Pool
	logger *slog.Logger
}

type Error struct{Code string}
func(e *Error) Error()string{return e.Code}
func failure(code string)*Error{return &Error{Code:code}}

type Permissions struct{
	IsAdmin bool `json:"is_admin"`
	CanBroadcast bool `json:"can_broadcast"`
}

type Club struct{
	ID string `json:"id"`
	Name string `json:"name"`
	IsActive bool `json:"is_active"`
	DeactivatedAt *time.Time `json:"deactivated_at"`
	CreatedAt time.Time `json:"created_at"`
	UpdatedAt time.Time `json:"updated_at"`
	Membership *Permissions `json:"membership"`
}

type Member struct{
	UserID string `json:"user_id"`
	DisplayName string `json:"display_name"`
	Email string `json:"email"`
	AuthMethod string `json:"auth_method"`
	Permissions
	CreatedAt time.Time `json:"created_at"`
	UpdatedAt time.Time `json:"updated_at"`
}

type User struct{
	ID string `json:"id"`
	DisplayName string `json:"display_name"`
	Email string `json:"email"`
	AuthMethod string `json:"auth_method"`
}

type Update struct{
	Name *string
	IsActive *bool
}

func New(ctx context.Context,pool *pgxpool.Pool,logger *slog.Logger)(*Service,error){
	var migrated bool
	if err:=pool.QueryRow(ctx,`SELECT to_regclass('public.clubs') IS NOT NULL
		AND to_regclass('public.club_memberships') IS NOT NULL
		AND to_regclass('public.club_invitations') IS NOT NULL
		AND to_regclass('public.teams') IS NOT NULL
		AND to_regclass('public.club_teams') IS NOT NULL
		AND to_regclass('public.team_badges') IS NOT NULL
		AND to_regclass('public.matches') IS NOT NULL`).Scan(&migrated);err!=nil{return nil,err}
	if !migrated{return nil,fmt.Errorf("club migrations are missing; run the migration command")}
	return &Service{pool:pool,logger:logger},nil
}

func ValidID(value string)bool{
	if len(value)!=36 || value[8]!='-' || value[13]!='-' || value[18]!='-' || value[23]!='-'{return false}
	var id pgtype.UUID
	return id.Scan(value)==nil
}

func validName(name string)bool{
	if utf8.RuneCountInString(name)<1 || utf8.RuneCountInString(name)>100{return false}
	for _,char:=range name{if unicode.IsControl(char){return false}}
	return true
}

// Lock the acting account before club rows. Mutations then lock the club so
// deactivation, membership changes and last-administrator checks are serialized.
func(s *Service) begin(ctx context.Context,actor string,superadmin bool)(pgx.Tx,error){
	if !ValidID(actor){return nil,failure("unauthorized")}
	tx,err:=s.pool.Begin(ctx)
	if err!=nil{return nil,err}
	var verified,enabled,global bool
	err=tx.QueryRow(ctx,`SELECT email_verified_at IS NOT NULL,disabled_at IS NULL,is_superadmin
		FROM users WHERE id=$1 FOR SHARE`,actor).Scan(&verified,&enabled,&global)
	if errors.Is(err,pgx.ErrNoRows) || (err==nil && !enabled){err=failure("unauthorized")}
	if err==nil && !verified{err=failure("email_not_verified")}
	if err==nil && superadmin && !global{err=failure("forbidden")}
	if err!=nil{rollback(tx);return nil,err}
	return tx,nil
}

func rollback(tx pgx.Tx){
	ctx,cancel:=context.WithTimeout(context.Background(),3*time.Second)
	defer cancel()
	tx.Rollback(ctx)
}

const clubColumns="c.id::text,c.name,c.deactivated_at IS NULL,c.deactivated_at,c.created_at,c.updated_at"

func scanClub(row pgx.Row)(Club,error){
	var club Club
	err:=row.Scan(&club.ID,&club.Name,&club.IsActive,&club.DeactivatedAt,&club.CreatedAt,&club.UpdatedAt)
	if errors.Is(err,pgx.ErrNoRows){return Club{},failure("club_not_found")}
	return club,err
}

func lockClub(ctx context.Context,tx pgx.Tx,id string)(Club,error){
	if !ValidID(id){return Club{},failure("invalid_club_id")}
	return scanClub(tx.QueryRow(ctx,"SELECT "+clubColumns+" FROM clubs c WHERE c.id=$1 FOR UPDATE",id))
}

func scanMember(row pgx.Row)(Member,error){
	var member Member
	err:=row.Scan(&member.UserID,&member.DisplayName,&member.Email,&member.AuthMethod,
		&member.IsAdmin,&member.CanBroadcast,&member.CreatedAt,&member.UpdatedAt)
	if errors.Is(err,pgx.ErrNoRows){return Member{},failure("member_not_found")}
	return member,err
}

const memberColumns="u.id::text,u.display_name,u.email,u.auth_method,m.is_admin,m.can_broadcast,m.created_at,m.updated_at"
