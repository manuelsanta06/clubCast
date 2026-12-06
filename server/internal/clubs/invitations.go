package clubs

import(
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
)

type Invitation struct{
	ID string `json:"id"`
	ClubID string `json:"club_id"`
	CreatedBy string `json:"created_by"`
	CreatedAt time.Time `json:"created_at"`
	ExpiresAt time.Time `json:"expires_at"`
	Status string `json:"status"`
	AcceptedBy *string `json:"accepted_by"`
}

type InvitationPreview struct{
	ClubID string `json:"club_id"`
	ClubName string `json:"club_name"`
	ExpiresAt time.Time `json:"expires_at"`
}

const invitationColumns=`i.id::text,i.club_id::text,i.created_by::text,i.created_at,i.expires_at,
	CASE WHEN i.accepted_at IS NOT NULL THEN 'accepted' WHEN i.revoked_at IS NOT NULL THEN 'revoked'
		WHEN i.expires_at<=clock_timestamp() THEN 'expired' ELSE 'pending' END,i.accepted_by::text`

func scanInvitation(row pgx.Row)(Invitation,error){
	var invitation Invitation
	err:=row.Scan(&invitation.ID,&invitation.ClubID,&invitation.CreatedBy,&invitation.CreatedAt,
		&invitation.ExpiresAt,&invitation.Status,&invitation.AcceptedBy)
	if errors.Is(err,pgx.ErrNoRows){return invitation,failure("invitation_not_found")}
	return invitation,err
}

func ValidInvitationToken(token string)bool{
	if len(token)!=43{return false}
	decoded,err:=base64.RawURLEncoding.DecodeString(token)
	return err==nil && len(decoded)==32 && base64.RawURLEncoding.EncodeToString(decoded)==token
}

func(s *Service) invitationManager(ctx context.Context,tx pgx.Tx,actor,id string,active bool)(Club,error){
	// Use the same lock order as deactivation and other membership mutations.
	if _,err:=lockClub(ctx,tx,id);err!=nil{return Club{},err}
	club,err:=readClub(ctx,tx,actor,id,true)
	if err!=nil{return Club{},err}
	if active && !club.IsActive{return Club{},failure("club_inactive")}
	return club,nil
}

func(s *Service) CreateInvitation(ctx context.Context,actor,id string)(Invitation,string,error){
	tx,err:=s.begin(ctx,actor,false)
	if err!=nil{return Invitation{},"",err}
	defer rollback(tx)
	if _,err:=s.invitationManager(ctx,tx,actor,id,true);err!=nil{return Invitation{},"",err}
	var count int
	if err:=tx.QueryRow(ctx,`SELECT count(*) FROM club_invitations WHERE club_id=$1
		AND expires_at>now() AND revoked_at IS NULL AND accepted_at IS NULL`,id).Scan(&count);err!=nil{return Invitation{},"",err}
	if count>=100{return Invitation{},"",failure("invitation_limit")}
	buffer:=make([]byte,32)
	if _,err:=rand.Read(buffer);err!=nil{return Invitation{},"",err}
	token:=base64.RawURLEncoding.EncodeToString(buffer)
	hash:=sha256.Sum256([]byte(token))
	invitation,err:=scanInvitation(tx.QueryRow(ctx,`INSERT INTO club_invitations AS i(club_id,created_by,token_hash)
		VALUES($1,$2,$3) RETURNING `+invitationColumns,id,actor,hash[:]))
	if err!=nil{return Invitation{},"",err}
	if err:=tx.Commit(ctx);err!=nil{return Invitation{},"",err}
	s.logger.Info("club invitation created","actor_id",actor,"club_id",id,"invitation_id",invitation.ID)
	return invitation,token,nil
}

func(s *Service) Invitations(ctx context.Context,actor,id,after string,limit int)([]Invitation,error){
	cursor,err:=page(after,limit)
	if err!=nil{return nil,err}
	tx,err:=s.begin(ctx,actor,false)
	if err!=nil{return nil,err}
	defer rollback(tx)
	if _,err:=readClub(ctx,tx,actor,id,true);err!=nil{return nil,err}
	rows,err:=tx.Query(ctx,"SELECT "+invitationColumns+` FROM club_invitations i
		WHERE club_id=$1 AND ($2::uuid IS NULL OR i.id>$2) ORDER BY i.id LIMIT $3`,id,cursor,limit+1)
	if err!=nil{return nil,err}
	items:=make([]Invitation,0)
	for rows.Next(){
		item,err:=scanInvitation(rows)
		if err!=nil{rows.Close();return nil,err}
		items=append(items,item)
	}
	err=rows.Err();rows.Close()
	if err!=nil{return nil,err}
	return items,tx.Commit(ctx)
}

func(s *Service) RevokeInvitation(ctx context.Context,actor,id,invitationID string)error{
	if !ValidID(invitationID){return failure("invitation_not_found")}
	tx,err:=s.begin(ctx,actor,false)
	if err!=nil{return err}
	defer rollback(tx)
	if _,err:=s.invitationManager(ctx,tx,actor,id,false);err!=nil{return err}
	item,err:=scanInvitation(tx.QueryRow(ctx,"SELECT "+invitationColumns+` FROM club_invitations i
		WHERE i.id=$1 AND i.club_id=$2 FOR UPDATE`,invitationID,id))
	if err!=nil{return err}
	if item.Status=="accepted"{return failure("invitation_used")}
	if _,err:=tx.Exec(ctx,"UPDATE club_invitations SET revoked_at=coalesce(revoked_at,now()) WHERE id=$1",invitationID);err!=nil{return err}
	if err:=tx.Commit(ctx);err!=nil{return err}
	s.logger.Info("club invitation revoked","actor_id",actor,"club_id",id,"invitation_id",invitationID)
	return nil
}

func(s *Service) tokenInvitation(ctx context.Context,tx pgx.Tx,token string,lock bool)(Invitation,Club,error){
	if !ValidInvitationToken(token){return Invitation{},Club{},failure("invitation_not_found")}
	hash:=sha256.Sum256([]byte(token))
	var id string
	err:=tx.QueryRow(ctx,"SELECT club_id::text FROM club_invitations WHERE token_hash=$1",hash[:]).Scan(&id)
	if errors.Is(err,pgx.ErrNoRows){return Invitation{},Club{},failure("invitation_not_found")}
	if err!=nil{return Invitation{},Club{},err}
	var club Club
	if lock{club,err=lockClub(ctx,tx,id)}else{club,err=scanClub(tx.QueryRow(ctx,"SELECT "+clubColumns+" FROM clubs c WHERE id=$1",id))}
	if err!=nil{return Invitation{},Club{},err}
	query:="SELECT "+invitationColumns+" FROM club_invitations i WHERE token_hash=$1"
	if lock{query+=" FOR UPDATE"}
	item,err:=scanInvitation(tx.QueryRow(ctx,query,hash[:]))
	if err!=nil{return item,club,err}
	if !club.IsActive{return item,club,failure("club_inactive")}
	return item,club,nil
}

func invitationAvailable(item Invitation)error{
	switch item.Status{
	case "accepted":return failure("invitation_used")
	case "revoked":return failure("invitation_revoked")
	case "expired":return failure("invitation_expired")
	}
	return nil
}

func(s *Service) acceptedInvitation(ctx context.Context,tx pgx.Tx,actor string,item Invitation)(bool,error){
	if item.Status!="accepted" || item.AcceptedBy==nil || *item.AcceptedBy!=actor{return false,nil}
	var allowed bool
	err:=tx.QueryRow(ctx,`SELECT EXISTS(SELECT 1 FROM club_memberships
		WHERE club_id=$1 AND user_id=$2 AND can_broadcast)`,item.ClubID,actor).Scan(&allowed)
	if err!=nil{return false,err}
	if !allowed{return false,failure("invitation_used")}
	return true,nil
}

func(s *Service) PreviewInvitation(ctx context.Context,actor,token string)(InvitationPreview,error){
	tx,err:=s.begin(ctx,actor,false)
	if err!=nil{return InvitationPreview{},err}
	defer rollback(tx)
	item,club,err:=s.tokenInvitation(ctx,tx,token,false)
	if err!=nil{return InvitationPreview{},err}
	retry,err:=s.acceptedInvitation(ctx,tx,actor,item)
	if err!=nil{return InvitationPreview{},err}
	if !retry{if err:=invitationAvailable(item);err!=nil{return InvitationPreview{},err}}
	return InvitationPreview{ClubID:club.ID,ClubName:club.Name,ExpiresAt:item.ExpiresAt},tx.Commit(ctx)
}

func(s *Service) AcceptInvitation(ctx context.Context,actor,token string)(Club,error){
	tx,err:=s.begin(ctx,actor,false)
	if err!=nil{return Club{},err}
	defer rollback(tx)
	item,club,err:=s.tokenInvitation(ctx,tx,token,true)
	if err!=nil{return Club{},err}
	// Retry by the same account is harmless, including after a lost HTTP response.
	// Do not regrant a permission that an administrator subsequently removed.
	retry,err:=s.acceptedInvitation(ctx,tx,actor,item)
	if err!=nil{return Club{},err}
	if retry{
		current,err:=readClub(ctx,tx,actor,club.ID,false)
		if err!=nil{return Club{},err}
		return current,tx.Commit(ctx)
	}
	if err:=invitationAvailable(item);err!=nil{return Club{},err}
	if _,err:=tx.Exec(ctx,`INSERT INTO club_memberships(club_id,user_id,can_broadcast) VALUES($1,$2,true)
		ON CONFLICT(club_id,user_id) DO UPDATE SET can_broadcast=true,updated_at=now()`,club.ID,actor);err!=nil{return Club{},err}
	if _,err:=tx.Exec(ctx,`UPDATE club_invitations SET accepted_by=$2,accepted_at=now() WHERE id=$1`,item.ID,actor);err!=nil{return Club{},err}
	club,err=readClub(ctx,tx,actor,club.ID,false)
	if err!=nil{return Club{},err}
	if err:=tx.Commit(ctx);err!=nil{return Club{},err}
	s.logger.Info("club invitation accepted","actor_id",actor,"club_id",club.ID,"invitation_id",item.ID)
	return club,nil
}

// Club administrators can remove broadcasting without altering admin rights.
func(s *Service) RemoveBroadcaster(ctx context.Context,actor,id,userID string)error{
	if !ValidID(userID){return failure("invalid_user_id")}
	tx,err:=s.begin(ctx,actor,false)
	if err!=nil{return err}
	defer rollback(tx)
	if _,err:=s.invitationManager(ctx,tx,actor,id,true);err!=nil{return err}
	var admin bool
	err=tx.QueryRow(ctx,"SELECT is_admin FROM club_memberships WHERE club_id=$1 AND user_id=$2",id,userID).Scan(&admin)
	if errors.Is(err,pgx.ErrNoRows){return failure("member_not_found")}
	if err!=nil{return err}
	if admin{
		_,err=tx.Exec(ctx,"UPDATE club_memberships SET can_broadcast=false,updated_at=now() WHERE club_id=$1 AND user_id=$2",id,userID)
	}else{_,err=tx.Exec(ctx,"DELETE FROM club_memberships WHERE club_id=$1 AND user_id=$2",id,userID)}
	if err!=nil{return err}
	if err:=tx.Commit(ctx);err!=nil{return err}
	s.logger.Info("club broadcasting permission removed","actor_id",actor,"club_id",id,"user_id",userID)
	return nil
}
