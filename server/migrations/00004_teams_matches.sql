-- +goose Up
CREATE TABLE team_badges(
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    png bytea NOT NULL CHECK(octet_length(png) BETWEEN 1 AND 524288),
    created_at timestamptz NOT NULL DEFAULT now()
);

-- Identity/ownership is separate from membership in a club's reusable catalog.
CREATE TABLE teams(
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    created_by_club_id uuid NOT NULL REFERENCES clubs(id) ON DELETE RESTRICT,
    name text NOT NULL CHECK(name=btrim(name) AND char_length(name) BETWEEN 1 AND 100),
    badge_id uuid REFERENCES team_badges(id) ON DELETE RESTRICT,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX teams_creator ON teams(created_by_club_id);

CREATE TABLE club_teams(
    club_id uuid NOT NULL REFERENCES clubs(id) ON DELETE RESTRICT,
    team_id uuid NOT NULL REFERENCES teams(id) ON DELETE RESTRICT,
    archived_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY(club_id,team_id)
);
CREATE INDEX club_teams_team ON club_teams(team_id,club_id);

CREATE TABLE matches(
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    club_id uuid NOT NULL REFERENCES clubs(id) ON DELETE RESTRICT,
    home_team_id uuid NOT NULL,
    away_team_id uuid NOT NULL,
    -- Empty title means an automatic title derived from the current team names.
    title text NOT NULL DEFAULT '' CHECK(title=btrim(title) AND char_length(title)<=100),
    description text NOT NULL DEFAULT '' CHECK(char_length(description)<=5000),
    scheduled_start_at timestamptz NOT NULL,
    period_duration_seconds integer NOT NULL DEFAULT 1500 CHECK(period_duration_seconds BETWEEN 1 AND 86400),
    countdown boolean NOT NULL DEFAULT false,
    state text NOT NULL DEFAULT 'draft' CHECK(state IN('draft','canceled')),
    canceled_at timestamptz,
    created_by uuid NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CHECK(home_team_id<>away_team_id),
    CHECK((state='canceled')=(canceled_at IS NOT NULL)),
    FOREIGN KEY(club_id,home_team_id) REFERENCES club_teams(club_id,team_id) ON DELETE RESTRICT,
    FOREIGN KEY(club_id,away_team_id) REFERENCES club_teams(club_id,team_id) ON DELETE RESTRICT
);
CREATE INDEX matches_schedule ON matches(club_id,scheduled_start_at,id);

-- +goose Down
DROP TABLE matches;
DROP TABLE club_teams;
DROP TABLE teams;
DROP TABLE team_badges;
