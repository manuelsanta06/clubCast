package clubs

import(
	"context"
	"errors"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
)

type Team struct{
	ID string `json:"id"`
	Name string `json:"name"`
	BadgeID *string `json:"badge_id"`
	IsActive bool `json:"is_active"`
	CreatedAt time.Time `json:"created_at"`
	UpdatedAt time.Time `json:"updated_at"`
}

type TeamUpdate struct{
	Name *string
	IsActive *bool
}

// Preparing a match is a club capability, not global platform administration.
func(s *Service) preparationClub(ctx context.Context,tx pgx.Tx,actor,id string,write bool)(Club,error){
	if write{if _,err:=lockClub(ctx,tx,id);err!=nil{return Club{},err}}
	club,err:=readClub(ctx,tx,actor,id,false)
	if err!=nil{return Club{},err}
	if club.Membership==nil{return Club{},failure("club_not_found")}
	if write{
		if !club.Membership.IsAdmin{return Club{},failure("forbidden")}
		if !club.IsActive{return Club{},failure("club_inactive")}
	}
	return club,nil
}

const teamColumns="t.id::text,t.name,t.badge_id::text,ct.archived_at IS NULL,t.created_at,greatest(t.updated_at,ct.updated_at)"

func scanTeam(row pgx.Row)(Team,error){
	var team Team
	err:=row.Scan(&team.ID,&team.Name,&team.BadgeID,&team.IsActive,&team.CreatedAt,&team.UpdatedAt)
	if errors.Is(err,pgx.ErrNoRows){return Team{},failure("team_not_found")}
	return team,err
}

func readTeam(ctx context.Context,tx pgx.Tx,clubID,id string,owned bool)(Team,error){
	if !ValidID(id){return Team{},failure("invalid_team_id")}
	return scanTeam(tx.QueryRow(ctx,"SELECT "+teamColumns+` FROM teams t JOIN club_teams ct ON ct.team_id=t.id
		WHERE ct.club_id=$1 AND t.id=$2 AND (NOT $3 OR t.created_by_club_id=$1)`,clubID,id,owned))
}

func(s *Service) Teams(ctx context.Context,actor,id,after string,limit int,includeInactive bool)([]Team,error){
	cursor,err:=page(after,limit)
	if err!=nil{return nil,err}
	tx,err:=s.begin(ctx,actor,false)
	if err!=nil{return nil,err}
	defer rollback(tx)
	if _,err:=s.preparationClub(ctx,tx,actor,id,false);err!=nil{return nil,err}
	rows,err:=tx.Query(ctx,"SELECT "+teamColumns+` FROM teams t JOIN club_teams ct ON ct.team_id=t.id
		WHERE ct.club_id=$1 AND ($2::uuid IS NULL OR t.id>$2) AND ($3 OR ct.archived_at IS NULL)
		ORDER BY t.id LIMIT $4`,id,cursor,includeInactive,limit+1)
	if err!=nil{return nil,err}
	teams:=make([]Team,0)
	for rows.Next(){
		team,err:=scanTeam(rows)
		if err!=nil{rows.Close();return nil,err}
		teams=append(teams,team)
	}
	err=rows.Err();rows.Close()
	if err!=nil{return nil,err}
	return teams,tx.Commit(ctx)
}

func(s *Service) Team(ctx context.Context,actor,id,teamID string)(Team,error){
	tx,err:=s.begin(ctx,actor,false)
	if err!=nil{return Team{},err}
	defer rollback(tx)
	if _,err:=s.preparationClub(ctx,tx,actor,id,false);err!=nil{return Team{},err}
	team,err:=readTeam(ctx,tx,id,teamID,false)
	if err!=nil{return Team{},err}
	return team,tx.Commit(ctx)
}

func(s *Service) CreateTeam(ctx context.Context,actor,id,name string)(Team,error){
	name=strings.TrimSpace(name)
	if !validName(name){return Team{},failure("invalid_team_name")}
	tx,err:=s.begin(ctx,actor,false)
	if err!=nil{return Team{},err}
	defer rollback(tx)
	if _,err:=s.preparationClub(ctx,tx,actor,id,true);err!=nil{return Team{},err}
	var teamID string
	if err:=tx.QueryRow(ctx,"INSERT INTO teams(created_by_club_id,name) VALUES($1,$2) RETURNING id::text",id,name).Scan(&teamID);err!=nil{return Team{},err}
	if _,err:=tx.Exec(ctx,"INSERT INTO club_teams(club_id,team_id) VALUES($1,$2)",id,teamID);err!=nil{return Team{},err}
	team,err:=readTeam(ctx,tx,id,teamID,true)
	if err!=nil{return Team{},err}
	if err:=tx.Commit(ctx);err!=nil{return Team{},err}
	s.logger.Info("team created","actor_id",actor,"club_id",id,"team_id",team.ID)
	return team,nil
}

func(s *Service) UpdateTeam(ctx context.Context,actor,id,teamID string,input TeamUpdate)(Team,error){
	if input.Name==nil && input.IsActive==nil{return Team{},failure("invalid_team_update")}
	if input.Name!=nil{
		name:=strings.TrimSpace(*input.Name)
		if !validName(name){return Team{},failure("invalid_team_name")}
		input.Name=&name
	}
	tx,err:=s.begin(ctx,actor,false)
	if err!=nil{return Team{},err}
	defer rollback(tx)
	if _,err:=s.preparationClub(ctx,tx,actor,id,true);err!=nil{return Team{},err}
	// Ownership is required for identity edits; catalog archival is local to a club.
	if _,err:=readTeam(ctx,tx,id,teamID,input.Name!=nil);err!=nil{return Team{},err}
	if input.Name!=nil{
		if _,err:=tx.Exec(ctx,"UPDATE teams SET name=$2,updated_at=now() WHERE id=$1",teamID,*input.Name);err!=nil{return Team{},err}
	}
	if input.IsActive!=nil{
		if _,err:=tx.Exec(ctx,`UPDATE club_teams SET updated_at=now(),archived_at=CASE WHEN $3 THEN NULL ELSE coalesce(archived_at,now()) END
			WHERE club_id=$1 AND team_id=$2`,id,teamID,*input.IsActive);err!=nil{return Team{},err}
	}
	team,err:=readTeam(ctx,tx,id,teamID,false)
	if err!=nil{return Team{},err}
	if err:=tx.Commit(ctx);err!=nil{return Team{},err}
	s.logger.Info("team updated","actor_id",actor,"club_id",id,"team_id",team.ID)
	return team,nil
}
