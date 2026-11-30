-- =====================================================================
-- exaatunes demo queries
-- =====================================================================
-- paste one query at a time into the web app's sql console (sidebar)
-- anything marked "Allow changes" needs that box ticked; everything else is read-only
-- each query notes what it shows and what our data returns
-- demo users: 1 = alex_rivera, 2 = maya_chen, 3 = jordan_blake, 4 = sam_patel

-- =====================================================================
-- query 1: top 10 most-played songs
-- purpose: the "Top Songs" chart, counted from every play in listening_history.
-- shows:   subquery in FROM, GROUP BY, JOIN with the song_details view (which adds album and artist names). counting plays first and only looking up names for the top 10 is a lot faster than joining every play
-- result:  "Quevedo: Bzrp Music Sessions, Vol. 52" is #1 with 4,571 plays, then "I'm Good (Blue)" (3,817) and "Unholy" (3,584). runs in about 50 ms
-- =====================================================================
SELECT d.song_title, d.artists, top.plays
FROM (SELECT song_id, count(*) AS plays
      FROM listening_history
      GROUP BY song_id
      ORDER BY plays DESC
      LIMIT 10) top
JOIN song_details d ON d.song_id = top.song_id
ORDER BY top.plays DESC;


-- =====================================================================
-- query 2: most-played genres + each genre's share of all plays
-- purpose: what kind of music people listen to most
-- shows:   3-table JOIN, GROUP BY, window function (sum(...) OVER ()) to turn counts into percentages
-- result:  pop's first w/ 27.6% of plays, then Electronic (17.0%), Rock (16.6%) and Hip-Hop (13.5%)
-- =====================================================================
SELECT g.genre_name,
       count(*) AS plays,
       round(100.0 * count(*) / sum(count(*)) OVER (), 1) AS percent_of_plays
FROM listening_history h
JOIN song_genre sg ON sg.song_id = h.song_id
JOIN genre g       ON g.genre_id = sg.genre_id
GROUP BY g.genre_name
ORDER BY plays DESC
LIMIT 10;


-- =====================================================================
-- query 3: top 3 artists for each demo user
-- purpose: "your top artists" for every user in one go
-- shows:   cte (WITH), window function ROW_NUMBER() OVER (PARTITION BY ...)
-- result:  you can see each user's taste: alex_rivera (pop) -> Sam Smith, The Weeknd, David Guetta
--          maya_chen (hip-hop, R&B) -> Eminem, Bizarrap, XXXTENTACION
--          jordan_blake (rock, metal) -> Arctic Monkeys, OneRepublic, The Neighbourhood
--          sam_patel (jazz, electronic) -> David Guetta, Billie Eilish, Calvin Harris
-- =====================================================================
WITH artist_plays AS (
    SELECT u.username, a.artist_name, count(*) AS plays
    FROM listening_history h
    JOIN app_user u     ON u.user_id = h.user_id
    JOIN song_artist sa ON sa.song_id = h.song_id AND sa.artist_position = 1
    JOIN artist a       ON a.artist_id = sa.artist_id
    WHERE h.user_id IN (1, 2, 3, 4)
    GROUP BY u.username, a.artist_name
),
ranked AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY username ORDER BY plays DESC, artist_name) AS rank
    FROM artist_plays
)
SELECT username, rank, artist_name, plays
FROM ranked
WHERE rank <= 3
ORDER BY username, rank;


-- =====================================================================
-- query 4: alex_rivera's listening by month
-- purpose: "listening over time" chart for one user
-- shows:   date_trunc to bucket timestamps by month, SUM of song lengths
-- result:  13 rows (the year before the db was built; first and last months are partial). full months are ~5,700-6,500 plays (330-375 hrs)
-- =====================================================================
SELECT to_char(date_trunc('month', h.played_at), 'YYYY-MM') AS month,
       count(*) AS plays,
       round(sum(s.duration_ms) / 3600000.0, 1) AS hours
FROM listening_history h
JOIN song s ON s.song_id = h.song_id
WHERE h.user_id = 1
GROUP BY 1
ORDER BY 1;


-- =====================================================================
-- query 5: songs alex_rivera keeps playing but hasn't liked (yet)
-- purpose: a basic recommendation ("you might want to like these").
-- shows:   NOT EXISTS (anti-join), GROUP BY with HAVING
-- result:  10 songs alex has played 28-29 times without liking (users like a song once they've played it 30 times)
-- =====================================================================
SELECT d.song_title, d.artists, count(*) AS times_played
FROM listening_history h
JOIN song_details d ON d.song_id = h.song_id
WHERE h.user_id = 1
  AND NOT EXISTS (SELECT 1 FROM liked_song l
                  WHERE l.user_id = 1 AND l.song_id = h.song_id)
GROUP BY d.song_id, d.song_title, d.artists
HAVING count(*) >= 20
ORDER BY times_played DESC, d.song_title
LIMIT 10;


-- =====================================================================
-- query 6: playlist overview
-- purpose: 15 biggest playlists w owner, collaborators, song count and length
-- shows:   LEFT JOIN (keeps empty playlists), GROUP BY, string_agg, COALESCE
-- result:  "Morning Commute" (jordan_blake, 131 songs, 469 min) is the biggest. empty playlists would still show up (0 songs) bc it's a LEFT JOIN
-- =====================================================================
SELECT p.playlist_id,
       p.playlist_name,
       owner.username AS owner,
       coalesce((SELECT string_agg(u.username, ', ')
                 FROM playlist_collaborator pc
                 JOIN app_user u ON u.user_id = pc.user_id
                 WHERE pc.playlist_id = p.playlist_id), '-') AS collaborators,
       count(ps.song_id) AS songs,
       round(coalesce(sum(s.duration_ms), 0) / 60000.0) AS minutes
FROM playlist p
JOIN app_user owner     ON owner.user_id = p.user_id
LEFT JOIN playlist_song ps ON ps.playlist_id = p.playlist_id
LEFT JOIN song s           ON s.song_id = ps.song_id
WHERE p.user_id IN (1, 2, 3, 4)
GROUP BY p.playlist_id, p.playlist_name, owner.username
ORDER BY songs DESC
LIMIT 15;


-- =====================================================================
-- query 7: CRUD on a playlist (create, read, update, delete)   [Allow changes]
-- purpose: all four basic operations back to back. The console shows the result of each statement, so you can follow every step
-- shows:   INSERT ... RETURNING, UPDATE, DELETE with ON DELETE CASCADE (deleting the playlist deletes its playlist_song rows too)
-- result:  creates the playlist, adds the 3 most popular songs, renames it, deletes it. the last result is 0, i.e. the playlist and its songs are gone
-- =====================================================================
-- create
INSERT INTO playlist (user_id, playlist_name, description)
VALUES (1, 'Demo Playlist', 'made live during the demo')
RETURNING playlist_id, playlist_name;

INSERT INTO playlist_song (playlist_id, song_id)
SELECT p.playlist_id, s.song_id
FROM playlist p, (SELECT song_id FROM song ORDER BY popularity DESC LIMIT 3) s
WHERE p.user_id = 1 AND p.playlist_name = 'Demo Playlist';

-- read
SELECT p.playlist_name, d.song_title, d.artists
FROM playlist p
JOIN playlist_song ps ON ps.playlist_id = p.playlist_id
JOIN song_details d   ON d.song_id = ps.song_id
WHERE p.user_id = 1 AND p.playlist_name = 'Demo Playlist';

-- update
UPDATE playlist SET playlist_name = 'Demo Playlist (renamed)'
WHERE user_id = 1 AND playlist_name = 'Demo Playlist';

SELECT playlist_id, playlist_name, description FROM playlist
WHERE user_id = 1 AND playlist_name LIKE 'Demo Playlist%';

-- delete (its songs go too, bc playlist_song has ON DELETE CASCADE)
DELETE FROM playlist WHERE user_id = 1 AND playlist_name = 'Demo Playlist (renamed)';

SELECT count(*) AS demo_playlists_left FROM playlist
WHERE user_id = 1 AND playlist_name LIKE 'Demo Playlist%';


-- =====================================================================
-- query 8: indexing, before and after   [Allow changes]
-- purpose: show how an index speeds up a lookup on our biggest table
-- shows:   EXPLAIN ANALYZE, CREATE INDEX. w no index postgres reads every row of listening_history (seq scan); with one it goes straight to the matching rows (index only scan)
-- result:  before: parallel seq scan over all 300,000 rows, ~30 ms
--          after: index only scan using idx_history_song, ~0.2 ms!!
-- =====================================================================
-- before: no index on song_id
EXPLAIN ANALYZE
SELECT count(*) FROM listening_history WHERE song_id = 42;

CREATE INDEX idx_history_song ON listening_history (song_id);

-- after: same query with the index
EXPLAIN ANALYZE
SELECT count(*) FROM listening_history WHERE song_id = 42;

-- drop it again so the demo can be rerun
DROP INDEX idx_history_song;


-- =====================================================================
-- query 9: trigger   [Allow changes]
-- purpose: an owner can't also be a collaborator on their own playlist. the trigger no_owner_as_collaborator (in tables/table_creation.sql) checks this on every insert, bc a CHECK constraint can't look at another table
-- run 9a and 9b SEPARATE
-- =====================================================================
-- 9a: maya_chen (user 2) owns "Gym Hype" (playlist 4), so the trigger blocks this
-- result: ERROR: User 2 already owns playlist 4, so they can't be a collaborator on it
INSERT INTO playlist_collaborator (playlist_id, user_id) VALUES (4, 2);

-- 9b: alex_rivera (user 1) doesn't own it, so this one goes through. ROLLBACK undoes it after
-- result: the insert works and playlist 4 lists alex_rivera as a collaborator (alongside jordan_blake, who was already one); ROLLBACK undoes it
BEGIN;
INSERT INTO playlist_collaborator (playlist_id, user_id) VALUES (4, 1);
SELECT pc.playlist_id, u.username AS collaborator
FROM playlist_collaborator pc JOIN app_user u ON u.user_id = pc.user_id
WHERE pc.playlist_id = 4;
ROLLBACK;


-- =====================================================================
-- query 10: concurrency - lost update, fixed with an isolation level   [Allow changes]
-- purpose: two people update the same song at once. each one reads the popularity score, waits, then writes "what I read + 1". 2 updates should mean the score goes up by 2
-- How:     open the SQL Console in TWO browser tabs. paste the same query in both, run it in tab A, then in tab B within a few secs. the pg_sleep makes each transaction slow enough to overlap
-- =====================================================================
-- 10a. the problem: READ COMMITTED (postgres default)
-- result: both tabs read 70 and both commit. 10c then shows 71, not 72: one of the two updates got lost
BEGIN ISOLATION LEVEL READ COMMITTED;
SELECT popularity FROM song WHERE song_id = 3012;            -- both tabs read 70
SELECT pg_sleep(10);                                          -- the other tab runs meanwhile
UPDATE song SET popularity = 71 WHERE song_id = 3012;         -- each writes what it read + 1
COMMIT;

-- 10b. the fix: REPEATABLE READ. same steps, different isolation level
-- result: tab A commits; tab B fails w/ "could not serialize access due to concurrent update", so nothing is lost. the app would then retry tab B's transaction: it'd read 71 and write 72
BEGIN ISOLATION LEVEL REPEATABLE READ;
SELECT popularity FROM song WHERE song_id = 3012;
SELECT pg_sleep(10);
UPDATE song SET popularity = 71 WHERE song_id = 3012;
COMMIT;

-- 10c. check the score, then reset to 70 for the next run
SELECT song_title, popularity FROM song WHERE song_id = 3012;
UPDATE song SET popularity = 70 WHERE song_id = 3012;