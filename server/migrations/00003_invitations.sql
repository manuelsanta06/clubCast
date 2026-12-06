-- +goose Up
CREATE TABLE club_invitations(
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    club_id uuid NOT NULL REFERENCES clubs(id) ON DELETE RESTRICT,
    created_by uuid NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    token_hash bytea NOT NULL UNIQUE CHECK(octet_length(token_hash)=32),
    created_at timestamptz NOT NULL DEFAULT now(),
    expires_at timestamptz NOT NULL DEFAULT now()+interval '10 hours',
    revoked_at timestamptz,
    accepted_at timestamptz,
    accepted_by uuid REFERENCES users(id) ON DELETE RESTRICT,
    CHECK(expires_at>created_at),
    CHECK((accepted_at IS NULL)=(accepted_by IS NULL)),
    CHECK(revoked_at IS NULL OR accepted_at IS NULL)
);
CREATE INDEX club_invitations_club ON club_invitations(club_id,id);

-- +goose Down
DROP TABLE club_invitations;
