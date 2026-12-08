package clubs

import(
	"bytes"
	"context"
	"errors"
	"image"
	_ "image/jpeg"
	"image/png"

	"github.com/jackc/pgx/v5"
	"golang.org/x/image/draw"
)

// Bound decode memory/concurrency before accepting compressed image contents.
const MaxBadgeUpload=4<<20
var badgeSlots=make(chan struct{},2)

func normalizeBadge(ctx context.Context,data []byte)([]byte,error){
	select{case badgeSlots<-struct{}{}:case <-ctx.Done():return nil,ctx.Err()}
	defer func(){<-badgeSlots}()
	config,format,err:=image.DecodeConfig(bytes.NewReader(data))
	if err!=nil || (format!="png" && format!="jpeg") || config.Width<1 || config.Height<1 ||
		config.Width>4096 || config.Height>4096 || int64(config.Width)*int64(config.Height)>4_194_304{
		return nil,failure("invalid_badge")
	}
	source,_,err:=image.Decode(bytes.NewReader(data))
	if err!=nil{return nil,failure("invalid_badge")}
	const side=256
	width,height:=side,side
	if config.Width>config.Height{height=max(1,side*config.Height/config.Width)}else{width=max(1,side*config.Width/config.Height)}
	target:=image.NewNRGBA(image.Rect(0,0,side,side))
	area:=image.Rect((side-width)/2,(side-height)/2,(side-width)/2+width,(side-height)/2+height)
	draw.ApproxBiLinear.Scale(target,area,source,source.Bounds(),draw.Src,nil)
	var result bytes.Buffer
	if err:=png.Encode(&result,target);err!=nil{return nil,err}
	return result.Bytes(),nil
}

func(s *Service) SetTeamBadge(ctx context.Context,actor,id,teamID string,data []byte)(Team,error){
	if len(data)>MaxBadgeUpload{return Team{},failure("badge_too_large")}
	// Authorize before decoding, then check again under the mutation lock.
	check,err:=s.begin(ctx,actor,false)
	if err!=nil{return Team{},err}
	defer rollback(check)
	club,err:=s.preparationClub(ctx,check,actor,id,false)
	if err!=nil{return Team{},err}
	if !club.Membership.IsAdmin{return Team{},failure("forbidden")}
	if !club.IsActive{return Team{},failure("club_inactive")}
	team,err:=readTeam(ctx,check,id,teamID,true)
	if err!=nil{return Team{},err}
	if err:=check.Commit(ctx);err!=nil{return Team{},err}
	var normalized []byte
	if data!=nil{
		normalized,err=normalizeBadge(ctx,data)
		if err!=nil{return Team{},err}
	}
	tx,err:=s.begin(ctx,actor,false)
	if err!=nil{return Team{},err}
	defer rollback(tx)
	if _,err:=s.preparationClub(ctx,tx,actor,id,true);err!=nil{return Team{},err}
	previous,err:=readTeam(ctx,tx,id,teamID,true)
	if err!=nil{return Team{},err}
	var badgeID *string
	if normalized!=nil{
		var created string
		if err:=tx.QueryRow(ctx,"INSERT INTO team_badges(png) VALUES($1) RETURNING id::text",normalized).Scan(&created);err!=nil{return Team{},err}
		badgeID=&created
	}
	if _,err:=tx.Exec(ctx,"UPDATE teams SET badge_id=$2,updated_at=now() WHERE id=$1",teamID,badgeID);err!=nil{return Team{},err}
	if previous.BadgeID!=nil{
		if _,err:=tx.Exec(ctx,`DELETE FROM team_badges b WHERE b.id=$1
			AND NOT EXISTS(SELECT 1 FROM teams t WHERE t.badge_id=b.id)`,*previous.BadgeID);err!=nil{return Team{},err}
	}
	team,err=readTeam(ctx,tx,id,teamID,true)
	if err!=nil{return Team{},err}
	if err:=tx.Commit(ctx);err!=nil{return Team{},err}
	s.logger.Info("team badge updated","actor_id",actor,"club_id",id,"team_id",team.ID)
	return team,nil
}

func(s *Service) Badge(ctx context.Context,actor,id,badgeID string)([]byte,error){
	if !ValidID(badgeID){return nil,failure("badge_not_found")}
	tx,err:=s.begin(ctx,actor,false)
	if err!=nil{return nil,err}
	defer rollback(tx)
	if _,err:=s.preparationClub(ctx,tx,actor,id,false);err!=nil{return nil,err}
	var data []byte
	err=tx.QueryRow(ctx,`SELECT png FROM team_badges b WHERE b.id=$2 AND
		EXISTS(SELECT 1 FROM club_teams ct JOIN teams t ON t.id=ct.team_id WHERE ct.club_id=$1 AND t.badge_id=b.id)`,
		id,badgeID).Scan(&data)
	if errors.Is(err,pgx.ErrNoRows){return nil,failure("badge_not_found")}
	if err!=nil{return nil,err}
	return data,tx.Commit(ctx)
}
