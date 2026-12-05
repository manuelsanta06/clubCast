package clubs

import(
	"context"
	"errors"
	"strings"

	"github.com/jackc/pgx/v5"
)

func(s *Service) Create(ctx context.Context,actor string,name string,adminID string)(Club,error){
	name=strings.TrimSpace(name)
	if !validName(name){return Club{},failure("invalid_club_name")}
	if !ValidID(adminID){return Club{},failure("invalid_user_id")}
	tx,err:=s.begin(ctx,actor,true)
	if err!=nil{return Club{},err}
	defer rollback(tx)
	if err:=eligibleUser(ctx,tx,adminID);err!=nil{return Club{},err}
	club,err:=scanClub(tx.QueryRow(ctx,`INSERT INTO clubs AS c(name) VALUES($1) RETURNING `+clubColumns,name))
	if err!=nil{return Club{},err}
	if _,err:=tx.Exec(ctx,`INSERT INTO club_memberships(club_id,user_id,is_admin) VALUES($1,$2,true)`,club.ID,adminID);err!=nil{return Club{},err}
	if strings.EqualFold(actor,adminID){club.Membership=&Permissions{IsAdmin:true}}
	if err:=tx.Commit(ctx);err!=nil{return Club{},err}
	s.logger.Info("club created","actor_id",actor,"club_id",club.ID,"admin_user_id",adminID)
	return club,nil
}

func(s *Service) Update(ctx context.Context,actor string,id string,input Update)(Club,error){
	if input.Name==nil && input.IsActive==nil{return Club{},failure("invalid_club_update")}
	if input.Name!=nil{
		name:=strings.TrimSpace(*input.Name)
		if !validName(name){return Club{},failure("invalid_club_name")}
		input.Name=&name
	}
	tx,err:=s.begin(ctx,actor,true)
	if err!=nil{return Club{},err}
	defer rollback(tx)
	if _,err:=lockClub(ctx,tx,id);err!=nil{return Club{},err}
	if _,err:=tx.Exec(ctx,`UPDATE clubs SET name=coalesce($2,name),
		deactivated_at=CASE WHEN $3::boolean IS NULL THEN deactivated_at
			WHEN $3 THEN NULL ELSE coalesce(deactivated_at,now()) END,
		updated_at=now() WHERE id=$1`,id,input.Name,input.IsActive);err!=nil{return Club{},err}
	club,err:=readClub(ctx,tx,actor,id,false)
	if err!=nil{return Club{},err}
	if err:=tx.Commit(ctx);err!=nil{return Club{},err}
	s.logger.Info("club updated","actor_id",actor,"club_id",id,"is_active",input.IsActive)
	return club,nil
}

func eligibleUser(ctx context.Context,tx pgx.Tx,id string)error{
	var eligible bool
	err:=tx.QueryRow(ctx,`SELECT email_verified_at IS NOT NULL AND disabled_at IS NULL
		FROM users WHERE id=$1 FOR SHARE`,id).Scan(&eligible)
	if errors.Is(err,pgx.ErrNoRows){return failure("user_not_found")}
	if err!=nil{return err}
	if !eligible{return failure("user_not_eligible")}
	return nil
}

func(s *Service) SetMember(ctx context.Context,actor string,id string,userID string,permissions Permissions)(Member,error){
	if !ValidID(userID){return Member{},failure("invalid_user_id")}
	if !permissions.IsAdmin && !permissions.CanBroadcast{return Member{},failure("invalid_permissions")}
	tx,err:=s.begin(ctx,actor,true)
	if err!=nil{return Member{},err}
	defer rollback(tx)
	if _,err:=lockClub(ctx,tx,id);err!=nil{return Member{},err}
	if err:=eligibleUser(ctx,tx,userID);err!=nil{return Member{},err}
	if !permissions.IsAdmin{
		if err:=keepAdministrator(ctx,tx,id,userID);err!=nil{return Member{},err}
	}
	if _,err:=tx.Exec(ctx,`INSERT INTO club_memberships(club_id,user_id,is_admin,can_broadcast)
		VALUES($1,$2,$3,$4) ON CONFLICT(club_id,user_id) DO UPDATE SET
		is_admin=EXCLUDED.is_admin,can_broadcast=EXCLUDED.can_broadcast,updated_at=now()`,
		id,userID,permissions.IsAdmin,permissions.CanBroadcast);err!=nil{return Member{},err}
	member,err:=scanMember(tx.QueryRow(ctx,"SELECT "+memberColumns+` FROM club_memberships m
		JOIN users u ON u.id=m.user_id WHERE m.club_id=$1 AND m.user_id=$2`,id,userID))
	if err!=nil{return Member{},err}
	if err:=tx.Commit(ctx);err!=nil{return Member{},err}
	s.logger.Info("club membership set","actor_id",actor,"club_id",id,"user_id",userID,
		"is_admin",permissions.IsAdmin,"can_broadcast",permissions.CanBroadcast)
	return member,nil
}

func(s *Service) RemoveMember(ctx context.Context,actor string,id string,userID string)error{
	if !ValidID(userID){return failure("invalid_user_id")}
	tx,err:=s.begin(ctx,actor,true)
	if err!=nil{return err}
	defer rollback(tx)
	if _,err:=lockClub(ctx,tx,id);err!=nil{return err}
	if err:=keepAdministrator(ctx,tx,id,userID);err!=nil{return err}
	result,err:=tx.Exec(ctx,"DELETE FROM club_memberships WHERE club_id=$1 AND user_id=$2",id,userID)
	if err!=nil{return err}
	if result.RowsAffected()==0{return failure("member_not_found")}
	if err:=tx.Commit(ctx);err!=nil{return err}
	s.logger.Info("club membership removed","actor_id",actor,"club_id",id,"user_id",userID)
	return nil
}

func keepAdministrator(ctx context.Context,tx pgx.Tx,id string,userID string)error{
	var last bool
	err:=tx.QueryRow(ctx,`SELECT EXISTS(SELECT 1 FROM club_memberships WHERE club_id=$1 AND user_id=$2 AND is_admin)
		AND NOT EXISTS(SELECT 1 FROM club_memberships m JOIN users u ON u.id=m.user_id
			WHERE m.club_id=$1 AND m.user_id<>$2 AND m.is_admin
			AND u.disabled_at IS NULL AND u.email_verified_at IS NOT NULL)`,id,userID).Scan(&last)
	if err!=nil{return err}
	if last{return failure("last_club_admin")}
	return nil
}
