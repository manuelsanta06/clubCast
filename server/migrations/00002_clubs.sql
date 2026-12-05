-- +goose Up
CREATE TABLE clubs(
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    name text NOT NULL CHECK(name=btrim(name) AND char_length(name) BETWEEN 1 AND 100),
    deactivated_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE club_memberships(
    club_id uuid NOT NULL REFERENCES clubs(id) ON DELETE RESTRICT,
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    is_admin boolean NOT NULL DEFAULT false,
    can_broadcast boolean NOT NULL DEFAULT false,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY(club_id,user_id),
    CHECK(is_admin OR can_broadcast)
);
CREATE INDEX club_memberships_user ON club_memberships(user_id,club_id);
CREATE INDEX users_email ON users(email);

-- +goose Down
DROP INDEX users_email;
DROP TABLE club_memberships;
DROP TABLE clubs;
