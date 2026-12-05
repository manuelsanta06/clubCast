-- +goose Up
CREATE TABLE users(
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    auth_method text NOT NULL CHECK(auth_method IN ('password','google')),
    email text NOT NULL CHECK(email=lower(btrim(email)) AND char_length(email) BETWEEN 3 AND 254),
    display_name text NOT NULL CHECK(char_length(btrim(display_name)) BETWEEN 1 AND 100),
    password_hash text CHECK(password_hash IS NULL OR char_length(password_hash) BETWEEN 1 AND 512),
    google_subject text CHECK(google_subject IS NULL OR char_length(google_subject) BETWEEN 1 AND 255),
    email_verified_at timestamptz,
    is_superadmin boolean NOT NULL DEFAULT false,
    disabled_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    last_login_at timestamptz,
    CHECK(
        (auth_method='password' AND password_hash IS NOT NULL AND google_subject IS NULL) OR
        (auth_method='google' AND password_hash IS NULL AND google_subject IS NOT NULL AND email_verified_at IS NOT NULL)
    )
);
CREATE UNIQUE INDEX users_password_email ON users(email) WHERE auth_method='password';
CREATE UNIQUE INDEX users_google_subject ON users(google_subject) WHERE auth_method='google';

CREATE TABLE sessions(
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    token_hash bytea NOT NULL UNIQUE CHECK(octet_length(token_hash)=32),
    client_name text NOT NULL DEFAULT '' CHECK(char_length(client_name)<=100),
    created_at timestamptz NOT NULL DEFAULT now(),
    expires_at timestamptz NOT NULL CHECK(expires_at>created_at),
    revoked_at timestamptz
);
CREATE INDEX sessions_user ON sessions(user_id);
CREATE INDEX sessions_expiry ON sessions(expires_at);

CREATE TABLE email_verifications(
    id text PRIMARY KEY CHECK(char_length(id)=43),
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    code_hash bytea NOT NULL CHECK(octet_length(code_hash)=32),
    pending_password_hash text NOT NULL,
    pending_display_name text NOT NULL CHECK(char_length(btrim(pending_display_name)) BETWEEN 1 AND 100),
    attempts integer NOT NULL DEFAULT 0 CHECK(attempts BETWEEN 0 AND 5),
    created_at timestamptz NOT NULL DEFAULT now(),
    expires_at timestamptz NOT NULL CHECK(expires_at>created_at),
    last_sent_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX email_verifications_user ON email_verifications(user_id);
CREATE INDEX email_verifications_expiry ON email_verifications(expires_at);

CREATE TABLE auth_rate_limits(
    key_hash bytea PRIMARY KEY CHECK(octet_length(key_hash)=32),
    attempts integer NOT NULL CHECK(attempts>0),
    expires_at timestamptz NOT NULL
);
CREATE INDEX auth_rate_limits_expiry ON auth_rate_limits(expires_at);

-- +goose Down
DROP TABLE auth_rate_limits;
DROP TABLE email_verifications;
DROP TABLE sessions;
DROP TABLE users;
