# EXAAtunes

Our CMPE 180B team project: a music streaming database (think a small Spotify) built in
PostgreSQL and hosted on Supabase. There's also a small web app we use for the demo.

**Team EXAA:** Xiaohui, Arye, Ehsan, Andrew

## What's in the database

The songs are real. We took the [Spotify Tracks Dataset](https://huggingface.co/datasets/maharshipandya/spotify-tracks-dataset)
and kept the songs with a popularity score of 70 or more. The users are 4 demo accounts,
and their playlists, likes and listening history are partly made by hand and partly
generated with `random()`.

| Table | Rows |
|---|---|
| song / artist / album | 3,012 / 1,880 / 2,407 |
| genre / song_genre / song_artist | 21 / 3,811 / 4,152 |
| app_user | 4 |
| playlist / playlist_song / playlist_collaborator | 42 / 2,974 / 44 |
| liked_song | 2,198 |
| listening_history | 300,000 (over the year before you build it) |

Each demo user has favorite genres (alex_rivera likes pop, maya_chen hip-hop and R&B,
jordan_blake rock and metal, sam_patel jazz and electronic), so most of their plays come
from those. The random data uses a fixed seed, so rebuilding picks the same songs every
time. The dates are counted back from the moment you build it, so the history always ends
"today" and the Play button in the app fits right in.

## Schema

12 tables, all in `tables/table_creation.sql`:

- **Catalog:** `artist`, `album` (belongs to its main artist), `song` (belongs to an album),
  `genre`, plus `song_artist` and `song_genre`, which link songs to their artists and genres.
  A song can have several artists, and `artist_position` says who's the main one (1) and
  who's featured (2 and up).
- **Users:** `app_user`, `liked_song` (who liked what, and when), and `listening_history`
  (one row per play, the biggest table).
- **Playlists:** `playlist` (owned by one user), `playlist_song`, and `playlist_collaborator`
  (other users who can edit a playlist).

There's also a `song_details` view that puts each song's album and artist names in one row,
and a trigger, `no_owner_as_collaborator`, that stops a playlist's owner from also being
added as a collaborator on it (a CHECK constraint can't do that, since the owner is in
another table). Foreign keys use `ON DELETE CASCADE` where it makes sense, so deleting a
playlist also deletes its songs and collaborators.

## What you need

- **PostgreSQL** for `psql` (and `pg_dump` for backups). Supabase runs Postgres 17, and
  we've tested with 17 and 18.
- **Python 3.9 or newer** for the web app and the concurrency test. The packages are in
  `requirements.txt` (FastAPI, uvicorn, psycopg, python-dotenv).
- **Git Bash** if you're on Windows and want to run the backup scripts.
- The database connection string, which goes in `.env` (see below).

## Files

```
tables/table_creation.sql    all the tables, the song_details view, and our trigger
data/load_spotify_data.sql   loads the songs from the CSV files in data/spotify/
data/demo_users.sql          the 4 demo users and their 12 playlists
data/generate_activity.sql   random plays, likes and extra playlists
data/clean_spotify_data.py   how we made data/spotify/*.csv from the original dataset
queries/queries.sql          the 10 queries we run in the demo
tests/                       test scripts and the output of our last run
backup_recovery/             backup and restore scripts
backend/                     the web app's server (Python, FastAPI)
frontend/                    the web pages (plain HTML, CSS and JavaScript)
```

## Building the database

You need `psql`, which comes with [PostgreSQL](https://www.postgresql.org/download/).
Run these from the repo root, in this order:

```
psql "<DATABASE_URL>" -f tables/table_creation.sql
psql "<DATABASE_URL>" -f data/load_spotify_data.sql
psql "<DATABASE_URL>" -f data/demo_users.sql
psql "<DATABASE_URL>" -f data/generate_activity.sql
```

`<DATABASE_URL>` is the connection string. For Supabase it's under Project > Connect >
"Session pooler". Heads up: `table_creation.sql` drops the tables first, so this wipes
whatever was in the database. Tell the team before running it on Supabase.

The whole thing takes under a minute. Since the listening history ends on the day you
build it, rebuild a day or two before a demo so the app's "last 30 days" numbers are full.

## Running the web app

1. Set up a virtual environment and install the packages (from the repo root):
   ```
   py -m venv .venv
   .venv\Scripts\Activate.ps1
   pip install -r requirements.txt
   ```
   On Mac/Linux it's `python3 -m venv .venv` and `source .venv/bin/activate`.
   If PowerShell won't run `Activate.ps1`, run `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` once.
2. Copy `.env.example` to `.env` and put the real `DATABASE_URL` in it. `.env` is in
   `.gitignore`, so the password never gets committed.
3. Start the server:
   ```
   uvicorn backend.main:app --reload
   ```
4. Go to http://localhost:8000

There's no login. The "Viewing as" menu in the sidebar switches between the demo users.
The app has three pages:

- **Home:** search for songs, the user's recently played songs and top artists from the
  last 30 days, their playlists, and a button to make a new one. "Play" adds a play to the
  listening history.
- **Playlist:** a playlist's songs, with buttons to play, like or remove them. The owner can
  rename or delete the playlist.
- **SQL Console:** runs whatever SQL you paste into it and shows the results. It's
  read-only unless you tick "Allow changes", and it understands `BEGIN ... COMMIT`, so
  you can run transactions in it.

All the SQL the app runs is in `backend/main.py`, with values passed as parameters
(never pasted into the SQL string), which is what keeps it safe from SQL injection.

## Demo queries

`queries/queries.sql` has the 10 queries we show in the demo. Each one says what it does
and what it returned for us. Paste them into the SQL Console one at a time:

1. Top 10 most-played songs
2. Most-played genres and their share of all plays
3. Each user's top 3 artists (window function)
4. One user's listening per month
5. Songs a user plays a lot but hasn't liked
6. Playlist overview with owners and collaborators
7. CRUD: create, read, update and delete a playlist
8. Indexing: EXPLAIN ANALYZE before and after adding an index (about 30 ms down to 0.2 ms)
9. Our trigger stopping a playlist owner from also being a collaborator
10. Concurrency: a lost update under READ COMMITTED, fixed with REPEATABLE READ
    (run it in two browser tabs at the same time)

## Tests

```
psql "<DATABASE_URL>" -f tests/tests.sql
python tests/concurrency_test.py
```

`tests.sql` checks that the data loaded, that there's no broken data (like a play for a
song that doesn't exist), that the constraints and the trigger reject bad rows, that CRUD
works, that a few query results come out right, and that transactions roll back
properly. `concurrency_test.py` runs two transactions at the same time to show the lost
update and the fix. Neither one changes the data. The output from our last run is in
`tests/test_results.txt`.

`concurrency_test.py` needs the virtual environment and `.env` from the web app setup.
In the `tests.sql` output, the ERROR lines under section 3 and the one in section 6 are
supposed to be there: those tests check that bad data gets rejected.

## Backup and restore

```
bash backup_recovery/backup.sh      # saves the data to backup_recovery/backup.sql
bash backup_recovery/recovery.sh    # rebuilds the tables and loads that backup back in
```

Both use the `DATABASE_URL` in `.env`. They're shell scripts, so on Windows run them from
Git Bash. The backup only covers our tables (the `public` schema), not Supabase's own.
Restoring replaces everything in the database, so take a fresh backup first if you're unsure.
`backup.sql` itself is in `.gitignore` (it's about 13 MB).

We tested this by backing up, restoring into an empty database, and checking that every
table came back with the same rows.

## Where to find each part of the project

| Requirement | Where |
|---|---|
| Creating the database | `tables/table_creation.sql` |
| Loading the data (1,000s of rows) | `data/` |
| CRUD | query 7 in `queries/queries.sql`, section 4 of `tests/tests.sql`, and the web app |
| Complex queries (joins, aggregates, window functions, subqueries) | queries 1-6 |
| Indexing with EXPLAIN ANALYZE before and after | query 8 |
| Trigger | `tables/table_creation.sql`, demo in query 9 |
| Transactions and isolation levels | query 10, section 6 of `tests/tests.sql` |
| Concurrency problem and fix | query 10 and `tests/concurrency_test.py` |
| Tests and their results | `tests/` |
| Backup and recovery | `backup_recovery/` |
