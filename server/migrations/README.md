# Migrations

This directory will contain versioned SQL migrations for the application schema.
There are no user, club, or broadcast tables yet, and the server does not modify
the schema automatically at startup.

The `scripts/initPostgres.sh` script only prepares the local database and its account
when Docker initializes an empty volume. It does not replace future migrations.

Once the first data model is defined, choose an existing migration tool and add the
first migration. Do not implement a custom migration runner.
