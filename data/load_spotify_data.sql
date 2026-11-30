-- loads the whole music catalog: 3,012 real spotify songs (popularity 70+) plus their 1,880 artists, 2,407 albums and 21 genres. run right after table_creation.sql, from the repo root w/ psql (\copy reads the files off machine)
-- the csvs in data/spotify/ come from data/clean_spotify_data.py, built off the spotify tracks dataset (huggingface.co/datasets/maharshipandya/spotify-tracks-dataset)

\copy genre       (genre_id, genre_name)                                           FROM 'data/spotify/genres.csv'      WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy artist      (artist_id, artist_name)                                         FROM 'data/spotify/artists.csv'     WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy album       (album_id, artist_id, album_title)                               FROM 'data/spotify/albums.csv'      WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy song        (song_id, album_id, song_title, duration_ms, spotify_id, popularity) FROM 'data/spotify/songs.csv'   WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy song_artist (song_id, artist_id, artist_position)                            FROM 'data/spotify/song_artist.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy song_genre  (song_id, genre_id)                                              FROM 'data/spotify/song_genre.csv'  WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')

-- this sets the sequence values to the highest value in the table, so the next insert will use the next value, this is important for the primary keys because they are auto-incremented
SELECT setval(pg_get_serial_sequence('genre',  'genre_id'),  (SELECT max(genre_id)  FROM genre));
SELECT setval(pg_get_serial_sequence('artist', 'artist_id'), (SELECT max(artist_id) FROM artist));
SELECT setval(pg_get_serial_sequence('album',  'album_id'),  (SELECT max(album_id)  FROM album));
SELECT setval(pg_get_serial_sequence('song',   'song_id'),   (SELECT max(song_id)   FROM song));
