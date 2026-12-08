package clubs

import(
	"context"
	"encoding/base64"
	"errors"
	"strings"
	"time"
	"unicode"
	"unicode/utf8"

	"github.com/jackc/pgx/v5"
)

type MatchTeam struct{
	ID string `json:"id"`
	Name string `json:"name"`
	BadgeID *string `json:"badge_id"`
}

type Match struct{
	ID string `json:"id"`
	ClubID string `json:"club_id"`
	Home MatchTeam `json:"home"`
	Away MatchTeam `json:"away"`
	Title string `json:"title"`
	TitleIsCustom bool `json:"title_is_custom"`
	Description string `json:"description"`
	ScheduledStartAt time.Time `json:"scheduled_start_at"`
	PeriodDurationSeconds int `json:"period_duration_seconds"`
	Countdown bool `json:"countdown"`
	State string `json:"state"`
	CanceledAt *time.Time `json:"canceled_at"`
	CreatedAt time.Time `json:"created_at"`
	UpdatedAt time.Time `json:"updated_at"`
}

// Pointer fields distinguish omitted values from explicit zero/false updates.
type MatchInput struct{
	HomeTeamID *string `json:"home_team_id"`
	AwayTeamID *string `json:"away_team_id"`
	Title *string `json:"title"`
	Description *string `json:"description"`
	ScheduledStartAt *time.Time `json:"scheduled_start_at"`
	PeriodDurationSeconds *int `json:"period_duration_seconds"`
	Countdown *bool `json:"countdown"`
}

const matchFrom=` FROM matches m JOIN teams home ON home.id=m.home_team_id JOIN teams away ON away.id=m.away_team_id `
const matchColumns=`m.id::text,m.club_id::text,home.id::text,home.name,home.badge_id::text,
	away.id::text,away.name,away.badge_id::text,m.title,m.description,m.scheduled_start_at,
	m.period_duration_seconds,m.countdown,m.state,m.canceled_at,m.created_at,
	greatest(m.updated_at,home.updated_at,away.updated_at)`

func scanMatch(row pgx.Row)(Match,error){
	var match Match
	err:=row.Scan(&match.ID,&match.ClubID,&match.Home.ID,&match.Home.Name,&match.Home.BadgeID,
		&match.Away.ID,&match.Away.Name,&match.Away.BadgeID,&match.Title,&match.Description,
		&match.ScheduledStartAt,&match.PeriodDurationSeconds,&match.Countdown,&match.State,
		&match.CanceledAt,&match.CreatedAt,&match.UpdatedAt)
	if errors.Is(err,pgx.ErrNoRows){return Match{},failure("match_not_found")}
	if err!=nil{return Match{},err}
	match.TitleIsCustom=match.Title!=""
	if !match.TitleIsCustom{
		home,away:=[]rune(match.Home.Name),[]rune(match.Away.Name)
		homeLimit,awayLimit:=48,48
		if len(home)<homeLimit{awayLimit=96-len(home)}
		if len(away)<awayLimit{homeLimit=96-len(away)}
		match.Title=string(home[:min(len(home),homeLimit)])+" vs "+string(away[:min(len(away),awayLimit)])
	}
	match.ScheduledStartAt=match.ScheduledStartAt.UTC()
	return match,nil
}

func readMatch(ctx context.Context,tx pgx.Tx,clubID,id string)(Match,error){
	if !ValidID(id){return Match{},failure("invalid_match_id")}
	return scanMatch(tx.QueryRow(ctx,"SELECT "+matchColumns+matchFrom+"WHERE m.club_id=$1 AND m.id=$2",clubID,id))
}

func MatchCursor(match Match)string{
	return base64.RawURLEncoding.EncodeToString([]byte(match.ScheduledStartAt.UTC().Format(time.RFC3339Nano)+"|"+match.ID))
}

func matchPage(after string,limit int)(any,any,error){
	if limit<1 || limit>100{return nil,nil,failure("invalid_page")}
	if after==""{return nil,nil,nil}
	if len(after)>128{return nil,nil,failure("invalid_cursor")}
	decoded,err:=base64.RawURLEncoding.DecodeString(after)
	parts:=strings.SplitN(string(decoded),"|",2)
	if err!=nil || len(parts)!=2 || !ValidID(parts[1]){return nil,nil,failure("invalid_cursor")}
	start,err:=time.Parse(time.RFC3339Nano,parts[0])
	if err!=nil || start.Year()<1 || start.Year()>9999{return nil,nil,failure("invalid_cursor")}
	return start.UTC(),parts[1],nil
}

func(s *Service) Matches(ctx context.Context,actor,id,after string,limit int,state string)([]Match,error){
	start,cursor,err:=matchPage(after,limit)
	if err!=nil{return nil,err}
	if state!="draft" && state!="canceled" && state!="all"{return nil,failure("invalid_match_filter")}
	tx,err:=s.begin(ctx,actor,false)
	if err!=nil{return nil,err}
	defer rollback(tx)
	club,err:=s.preparationClub(ctx,tx,actor,id,false)
	if err!=nil{return nil,err}
	items:=make([]Match,0)
	// No drafts/canceled events are available to transmitters. YouTube publication
	// will introduce scheduled matches in the next lifecycle change.
	if !club.Membership.IsAdmin{return items,tx.Commit(ctx)}
	rows,err:=tx.Query(ctx,"SELECT "+matchColumns+matchFrom+`WHERE m.club_id=$1
		AND ($2::timestamptz IS NULL OR (m.scheduled_start_at,m.id)>($2,$3::uuid))
		AND ($4='all' OR m.state=$4) ORDER BY m.scheduled_start_at,m.id LIMIT $5`,id,start,cursor,state,limit+1)
	if err!=nil{return nil,err}
	for rows.Next(){
		match,err:=scanMatch(rows)
		if err!=nil{rows.Close();return nil,err}
		items=append(items,match)
	}
	err=rows.Err();rows.Close()
	if err!=nil{return nil,err}
	return items,tx.Commit(ctx)
}

func(s *Service) Match(ctx context.Context,actor,id,matchID string)(Match,error){
	tx,err:=s.begin(ctx,actor,false)
	if err!=nil{return Match{},err}
	defer rollback(tx)
	club,err:=s.preparationClub(ctx,tx,actor,id,false)
	if err!=nil{return Match{},err}
	if !club.Membership.IsAdmin{return Match{},failure("match_not_found")}
	match,err:=readMatch(ctx,tx,id,matchID)
	if err!=nil{return Match{},err}
	return match,tx.Commit(ctx)
}

func applyMatchInput(match Match,input MatchInput)(Match,error){
	if input.HomeTeamID!=nil{match.Home.ID=strings.ToLower(*input.HomeTeamID)}
	if input.AwayTeamID!=nil{match.Away.ID=strings.ToLower(*input.AwayTeamID)}
	if !ValidID(match.Home.ID) || !ValidID(match.Away.ID){return Match{},failure("invalid_team_id")}
	if match.Home.ID==match.Away.ID{return Match{},failure("same_match_team")}
	if input.Title!=nil{match.Title=strings.TrimSpace(*input.Title)}else if !match.TitleIsCustom{match.Title=""}
	if match.Title!="" && !validName(match.Title){return Match{},failure("invalid_match_title")}
	if input.Description!=nil{match.Description=*input.Description}
	if utf8.RuneCountInString(match.Description)>5000{return Match{},failure("invalid_match_description")}
	for _,char:=range match.Description{
		if unicode.IsControl(char) && char!='\n' && char!='\r' && char!='\t'{return Match{},failure("invalid_match_description")}
	}
	if input.ScheduledStartAt!=nil{match.ScheduledStartAt=input.ScheduledStartAt.UTC()}
	if match.ScheduledStartAt.IsZero() || match.ScheduledStartAt.Year()<1 || match.ScheduledStartAt.Year()>9999{
		return Match{},failure("invalid_match_start")
	}
	if input.PeriodDurationSeconds!=nil{match.PeriodDurationSeconds=*input.PeriodDurationSeconds}
	if match.PeriodDurationSeconds<1 || match.PeriodDurationSeconds>86400{return Match{},failure("invalid_period_duration")}
	if input.Countdown!=nil{match.Countdown=*input.Countdown}
	return match,nil
}

func validateMatchTeams(ctx context.Context,tx pgx.Tx,id string,match,previous Match)error{
	for _,selection:=range []struct{id,previous string}{{match.Home.ID,previous.Home.ID},{match.Away.ID,previous.Away.ID}}{
		team,err:=readTeam(ctx,tx,id,selection.id,false)
		if err!=nil{return err}
		if !team.IsActive && selection.id!=selection.previous{return failure("team_inactive")}
	}
	return nil
}

func(s *Service) CreateMatch(ctx context.Context,actor,id string,input MatchInput)(Match,error){
	match,err:=applyMatchInput(Match{PeriodDurationSeconds:1500},input)
	if err!=nil{return Match{},err}
	tx,err:=s.begin(ctx,actor,false)
	if err!=nil{return Match{},err}
	defer rollback(tx)
	if _,err:=s.preparationClub(ctx,tx,actor,id,true);err!=nil{return Match{},err}
	if err:=validateMatchTeams(ctx,tx,id,match,Match{});err!=nil{return Match{},err}
	var matchID string
	err=tx.QueryRow(ctx,`INSERT INTO matches(club_id,home_team_id,away_team_id,title,description,
		scheduled_start_at,period_duration_seconds,countdown,created_by) VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9)
		RETURNING id::text`,id,match.Home.ID,match.Away.ID,match.Title,match.Description,
		match.ScheduledStartAt,match.PeriodDurationSeconds,match.Countdown,actor).Scan(&matchID)
	if err!=nil{return Match{},err}
	match,err=readMatch(ctx,tx,id,matchID)
	if err!=nil{return Match{},err}
	if err:=tx.Commit(ctx);err!=nil{return Match{},err}
	s.logger.Info("match draft created","actor_id",actor,"club_id",id,"match_id",match.ID)
	return match,nil
}

func(s *Service) UpdateMatch(ctx context.Context,actor,id,matchID string,input MatchInput)(Match,error){
	if input.HomeTeamID==nil && input.AwayTeamID==nil && input.Title==nil && input.Description==nil &&
		input.ScheduledStartAt==nil && input.PeriodDurationSeconds==nil && input.Countdown==nil{return Match{},failure("invalid_match_update")}
	tx,err:=s.begin(ctx,actor,false)
	if err!=nil{return Match{},err}
	defer rollback(tx)
	if _,err:=s.preparationClub(ctx,tx,actor,id,true);err!=nil{return Match{},err}
	previous,err:=readMatch(ctx,tx,id,matchID)
	if err!=nil{return Match{},err}
	if previous.State!="draft"{return Match{},failure("invalid_match_state")}
	match,err:=applyMatchInput(previous,input)
	if err!=nil{return Match{},err}
	if err:=validateMatchTeams(ctx,tx,id,match,previous);err!=nil{return Match{},err}
	_,err=tx.Exec(ctx,`UPDATE matches SET home_team_id=$3,away_team_id=$4,title=$5,description=$6,
		scheduled_start_at=$7,period_duration_seconds=$8,countdown=$9,updated_at=now() WHERE club_id=$1 AND id=$2`,
		id,matchID,match.Home.ID,match.Away.ID,match.Title,match.Description,match.ScheduledStartAt,match.PeriodDurationSeconds,match.Countdown)
	if err!=nil{return Match{},err}
	match,err=readMatch(ctx,tx,id,matchID)
	if err!=nil{return Match{},err}
	if err:=tx.Commit(ctx);err!=nil{return Match{},err}
	s.logger.Info("match draft updated","actor_id",actor,"club_id",id,"match_id",match.ID)
	return match,nil
}

func(s *Service) CancelMatch(ctx context.Context,actor,id,matchID string)(Match,error){
	tx,err:=s.begin(ctx,actor,false)
	if err!=nil{return Match{},err}
	defer rollback(tx)
	if _,err:=s.preparationClub(ctx,tx,actor,id,true);err!=nil{return Match{},err}
	match,err:=readMatch(ctx,tx,id,matchID)
	if err!=nil{return Match{},err}
	if match.State!="draft" && match.State!="canceled"{return Match{},failure("invalid_match_state")}
	if _,err:=tx.Exec(ctx,`UPDATE matches SET state='canceled',canceled_at=coalesce(canceled_at,now()),updated_at=now()
		WHERE club_id=$1 AND id=$2 AND state='draft'`,id,matchID);err!=nil{return Match{},err}
	match,err=readMatch(ctx,tx,id,matchID)
	if err!=nil{return Match{},err}
	if err:=tx.Commit(ctx);err!=nil{return Match{},err}
	s.logger.Info("match draft canceled","actor_id",actor,"club_id",id,"match_id",match.ID)
	return match,nil
}
