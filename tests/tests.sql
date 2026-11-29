-- these are test queries to run on the database to make sure it's working correctly and that it loaded everything we needed it to
-- Run from the repo root:  psql "<DATABASE_URL>" -f tests/tests.sql
-- Our last run is saved in tests/test_results.txt.
-- Nothing here changes the data: every test that writes is undone with ROLLBACK.


\echo '========== 1. Data loaded =========='

\echo 'Expect 4 demo users (ids 1-4)'
SELECT count(*) AS demo_users FROM app_user WHERE user_id BETWEEN 1 AND 4;
\echo 'Expect 3012 songs, 1880 artists, 2407 albums, 21 genres'
SELECT (SELECT count(*) FROM song)   AS songs,
       (SELECT count(*) FROM artist) AS artists,
       (SELECT count(*) FROM album)  AS albums,
       (SELECT count(*) FROM genre)  AS genres;
\echo 'Expect at least 42 playlists'
SELECT count(*) AS playlists FROM playlist;
\echo 'Expect at least 300000 plays'
SELECT count(*) AS plays FROM listening_history;
\echo 'Expect every demo playlist (1-12) to have songs, so 0 empty ones'
SELECT count(*) AS empty_demo_playlists FROM playlist p
WHERE p.playlist_id <= 12
  AND NOT EXISTS (SELECT 1 FROM playlist_song ps WHERE ps.playlist_id = p.playlist_id);


\echo '========== 2. Data integrity (every count should be 0) =========='

\echo 'plays with a missing user or song'
SELECT count(*) FROM listening_history h
WHERE NOT EXISTS (SELECT 1 FROM app_user u WHERE u.user_id = h.user_id)
   OR NOT EXISTS (SELECT 1 FROM song s WHERE s.song_id = h.song_id);
\echo 'playlist songs with a missing playlist or song'
SELECT count(*) FROM playlist_song ps
WHERE NOT EXISTS (SELECT 1 FROM playlist p WHERE p.playlist_id = ps.playlist_id)
   OR NOT EXISTS (SELECT 1 FROM song s WHERE s.song_id = ps.song_id);
\echo 'likes with a missing user or song'
SELECT count(*) FROM liked_song l
WHERE NOT EXISTS (SELECT 1 FROM app_user u WHERE u.user_id = l.user_id)
   OR NOT EXISTS (SELECT 1 FROM song s WHERE s.song_id = l.song_id);
\echo 'owner also listed as collaborator'
SELECT count(*) FROM playlist_collaborator pc
JOIN playlist p ON p.playlist_id = pc.playlist_id
WHERE p.user_id = pc.user_id;
\echo 'songs with no artist, songs with no genre'
SELECT (SELECT count(*) FROM song s
        WHERE NOT EXISTS (SELECT 1 FROM song_artist sa WHERE sa.song_id = s.song_id)) AS no_artist,
       (SELECT count(*) FROM song s
        WHERE NOT EXISTS (SELECT 1 FROM song_genre sg WHERE sg.song_id = s.song_id))  AS no_genre;
\echo 'plays dated in the future'
SELECT count(*) FROM listening_history WHERE played_at > now();


\echo '========== 3. Constraints reject bad data (each one should print an ERROR) =========='

\echo 'Expect ERROR: foreign key (album 999999 does not exist)'
BEGIN;
INSERT INTO song (album_id, song_title, duration_ms) VALUES (999999, 'Test Song', 200000);
ROLLBACK;

\echo 'Expect ERROR: check constraint (song length must be more than 0)'
BEGIN;
INSERT INTO song (album_id, song_title, duration_ms) VALUES (1, 'Test Song', 0);
ROLLBACK;

\echo 'Expect ERROR: check constraint (popularity must be 0-100)'
BEGIN;
UPDATE song SET popularity = 150 WHERE song_id = 1;
ROLLBACK;

\echo 'Expect ERROR: unique (username alex_rivera is taken)'
BEGIN;
INSERT INTO app_user (username, email, password_hash) VALUES ('alex_rivera', 'new@example.com', 'x');
ROLLBACK;

\echo 'Expect ERROR: duplicate key (a song can only be in a playlist once)'
BEGIN;
INSERT INTO playlist_song (playlist_id, song_id)
SELECT playlist_id, song_id FROM playlist_song WHERE playlist_id = 1 LIMIT 1;
ROLLBACK;

\echo 'Expect ERROR: check constraint (playlist name cannot be blank)'
BEGIN;
INSERT INTO playlist (user_id, playlist_name) VALUES (1, '   ');
ROLLBACK;

\echo 'Expect ERROR from our trigger (maya_chen owns playlist 4, so she cannot be a collaborator on it)'
BEGIN;
INSERT INTO playlist_collaborator (playlist_id, user_id) VALUES (4, 2);
ROLLBACK;


\echo '========== 4. CRUD on a playlist (undone at the end) =========='

BEGIN;
\echo 'Create: expect INSERT 0 1, then INSERT 0 3'
INSERT INTO playlist (user_id, playlist_name) VALUES (1, 'Test Playlist');
INSERT INTO playlist_song (playlist_id, song_id)
SELECT p.playlist_id, s.song_id
FROM playlist p, (SELECT song_id FROM song ORDER BY song_id LIMIT 3) s
WHERE p.user_id = 1 AND p.playlist_name = 'Test Playlist';
\echo 'Read: expect 1 playlist with 3 songs'
SELECT p.playlist_name, count(ps.song_id) AS songs
FROM playlist p LEFT JOIN playlist_song ps ON ps.playlist_id = p.playlist_id
WHERE p.user_id = 1 AND p.playlist_name = 'Test Playlist'
GROUP BY p.playlist_name;
\echo 'Update: expect the new name'
UPDATE playlist SET playlist_name = 'Test Playlist Renamed'
WHERE user_id = 1 AND playlist_name = 'Test Playlist';
SELECT playlist_name FROM playlist WHERE user_id = 1 AND playlist_name LIKE 'Test Playlist%';
\echo 'Delete: expect 0 playlists and 0 orphan playlist songs left (ON DELETE CASCADE)'
DELETE FROM playlist WHERE user_id = 1 AND playlist_name = 'Test Playlist Renamed';
SELECT (SELECT count(*) FROM playlist WHERE playlist_name LIKE 'Test Playlist%') AS playlists_left,
       (SELECT count(*) FROM playlist_song ps
        WHERE NOT EXISTS (SELECT 1 FROM playlist p WHERE p.playlist_id = ps.playlist_id)) AS orphan_songs;
ROLLBACK;


\echo '========== 5. Query results =========='

\echo 'Top song: expect Quevedo: Bzrp Music Sessions, Vol. 52'
SELECT d.song_title, top.plays
FROM (SELECT song_id, count(*) AS plays FROM listening_history
      GROUP BY song_id ORDER BY plays DESC LIMIT 1) top
JOIN song_details d ON d.song_id = top.song_id;

\echo 'Genre shares: expect the percentages to add up to 100'
SELECT round(sum(pct)) AS total_percent
FROM (SELECT 100.0 * count(*) / sum(count(*)) OVER () AS pct
      FROM listening_history h JOIN song_genre sg ON sg.song_id = h.song_id
      GROUP BY sg.genre_id) x;

\echo 'Each demo user listens mostly to their favorite genres: expect Pop, Hip-Hop, Rock, Electronic'
SELECT DISTINCT ON (h.user_id) h.user_id, g.genre_name, count(*) AS plays
FROM listening_history h
JOIN song_genre sg ON sg.song_id = h.song_id
JOIN genre g       ON g.genre_id = sg.genre_id
WHERE h.user_id BETWEEN 1 AND 4
GROUP BY h.user_id, g.genre_name
ORDER BY h.user_id, plays DESC;

\echo 'song_details view: expect one row per song (3012)'
SELECT count(*) AS rows_in_view FROM song_details;


\echo '========== 6. Transactions =========='

\echo 'Atomicity: the 2nd insert fails, so COMMIT turns into a ROLLBACK. Expect an ERROR, then ROLLBACK, then 0.'
BEGIN;
INSERT INTO playlist (user_id, playlist_name) VALUES (1, 'Atomic Test');
INSERT INTO playlist_song (playlist_id, song_id) VALUES (-1, -1);
COMMIT;
SELECT count(*) AS atomic_test_playlists FROM playlist WHERE playlist_name = 'Atomic Test';

\echo 'Rollback: a deleted like comes back after ROLLBACK. Expect the same count before and after.'
SELECT count(*) AS likes_before FROM liked_song WHERE user_id = 1;
BEGIN;
DELETE FROM liked_song WHERE user_id = 1;
SELECT count(*) AS likes_inside_transaction FROM liked_song WHERE user_id = 1;
ROLLBACK;
SELECT count(*) AS likes_after FROM liked_song WHERE user_id = 1;

\echo 'Concurrency (two sessions at once) is tested by tests/concurrency_test.py.'
