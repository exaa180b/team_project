"""db access: 1 shared connection pool + sql run helper"""
import os

from dotenv import load_dotenv
from psycopg.rows import dict_row
from psycopg_pool import ConnectionPool

load_dotenv()

pool = ConnectionPool(
    os.environ["DATABASE_URL"],
    min_size=1,
    max_size=5,
    kwargs={"row_factory": dict_row},   # rows come back as dicts {"song_title": ...}
    open=False,                         # opened on app startup (see main.py)
)


def run(conn, sql, params=None):
    """Runs one SQL statement, returns its rows ([] if there aren't any).
    ALWAYS PASS VALS THROUGH 'params' (%(name)s in sql). don't build string from scratch.
    psycopg sends separate from sql which stops injection.
    """
    cur = conn.execute(sql, params)
    return cur.fetchall() if cur.description else []
