package clubs

import(
	"context"
	"errors"

	"github.com/jackc/pgx/v5"
	"github.com/manuelsanta06/clubCast/server/internal/auth"
)

func page(after string,limit int)(any,error){
	if limit<1 || limit>100{return nil,failure("invalid_page")}
	if after==""{return nil,nil}
	if !ValidID(after){return nil,failure("invalid_cursor")}
	return after,nil
}

func(s *Service) List(ctx context.Context,actor string,all bool,after string,limit int)([]Club,error){
	cursor,err:=page(after,limit)
	if err!=nil{return nil,err}
	tx,err:=s.begin(ctx,actor,all)
	if err!=nil{return nil,err}
	defer rollback(tx)
	rows,err:=tx.Query(ctx,"SELECT "+clubColumns+`,m.is_admin,m.can_broadcast FROM clubs c
		LEFT JOIN club_memberships m ON m.club_id=c.id AND m.user_id=$1
		WHERE ($2::uuid IS NULL OR c.id>$2) AND ($3 OR m.user_id IS NOT NULL)
		ORDER BY c.id LIMIT $4`,actor,cursor,all,limit+1)
	if err!=nil{return nil,err}
	clubs:=make([]Club,0)
	for rows.Next(){
		var club Club
		var admin,broadcast *bool
		if err:=rows.Scan(&club.ID,&club.Name,&club.IsActive,&club.DeactivatedAt,&club.CreatedAt,&club.UpdatedAt,
			&admin,&broadcast);err!=nil{rows.Close();return nil,err}
		if admin!=nil{club.Membership=&Permissions{IsAdmin:*admin,CanBroadcast:*broadcast}}
		clubs=append(clubs,club)
	}
	err=rows.Err()
	rows.Close()
	if err!=nil{return nil,err}
	return clubs,tx.Commit(ctx)
}

func readClub(ctx context.Context,tx pgx.Tx,actor string,id string,manage bool)(Club,error){
	if !ValidID(id){return Club{},failure("invalid_club_id")}
	var club Club
	var admin,broadcast *bool
	err:=tx.QueryRow(ctx,"SELECT "+clubColumns+`,m.is_admin,m.can_broadcast FROM clubs c
		JOIN users a ON a.id=$1 LEFT JOIN club_memberships m ON m.club_id=c.id AND m.user_id=a.id
		WHERE c.id=$2 AND (a.is_superadmin OR m.user_id IS NOT NULL)
		AND (NOT $3 OR a.is_superadmin OR m.is_admin)`,actor,id,manage).Scan(
		&club.ID,&club.Name,&club.IsActive,&club.DeactivatedAt,&club.CreatedAt,&club.UpdatedAt,&admin,&broadcast)
	if errors.Is(err,pgx.ErrNoRows){return Club{},failure("club_not_found")}
	if admin!=nil{club.Membership=&Permissions{IsAdmin:*admin,CanBroadcast:*broadcast}}
	return club,err
}

func(s *Service) Get(ctx context.Context,actor string,id string)(Club,error){
	tx,err:=s.begin(ctx,actor,false)
	if err!=nil{return Club{},err}
	defer rollback(tx)
	club,err:=readClub(ctx,tx,actor,id,false)
	if err!=nil{return Club{},err}
	return club,tx.Commit(ctx)
}

func(s *Service) Members(ctx context.Context,actor string,id string,after string,limit int)([]Member,error){
	cursor,err:=page(after,limit)
	if err!=nil{return nil,err}
	tx,err:=s.begin(ctx,actor,false)
	if err!=nil{return nil,err}
	defer rollback(tx)
	if _,err:=readClub(ctx,tx,actor,id,true);err!=nil{return nil,err}
	rows,err:=tx.Query(ctx,"SELECT "+memberColumns+` FROM club_memberships m
		JOIN users u ON u.id=m.user_id WHERE m.club_id=$1 AND ($2::uuid IS NULL OR m.user_id>$2)
		ORDER BY m.user_id LIMIT $3`,id,cursor,limit+1)
	if err!=nil{return nil,err}
	members:=make([]Member,0)
	for rows.Next(){
		member,err:=scanMember(rows)
		if err!=nil{rows.Close();return nil,err}
		members=append(members,member)
	}
	err=rows.Err()
	rows.Close()
	if err!=nil{return nil,err}
	return members,tx.Commit(ctx)
}

func(s *Service) FindUsers(ctx context.Context,actor string,email string)([]User,error){
	email,err:=auth.NormalizeEmail(email)
	if err!=nil{return nil,failure("invalid_email")}
	tx,err:=s.begin(ctx,actor,true)
	if err!=nil{return nil,err}
	defer rollback(tx)
	rows,err:=tx.Query(ctx,`SELECT id::text,display_name,email,auth_method FROM users
		WHERE email=$1 AND email_verified_at IS NOT NULL AND disabled_at IS NULL ORDER BY id LIMIT 100`,email)
	if err!=nil{return nil,err}
	users:=make([]User,0)
	for rows.Next(){
		var user User
		if err:=rows.Scan(&user.ID,&user.DisplayName,&user.Email,&user.AuthMethod);err!=nil{rows.Close();return nil,err}
		users=append(users,user)
	}
	err=rows.Err()
	rows.Close()
	if err!=nil{return nil,err}
	return users,tx.Commit(ctx)
}
