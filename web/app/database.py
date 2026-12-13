import os
import psycopg
from psycopg.rows import dict_row


def connect(write=False):
    return psycopg.connect(
        host=os.environ.get('DB_HOST', '127.0.0.1'),
        port=os.environ.get('DB_PORT', '5432'),
        dbname=os.environ.get('DB_NAME', 'portal'),
        user=os.environ.get('DB_USER', 'portal_app'),
        password=os.environ.get('DB_PASSWORD', ''),
        connect_timeout=5, row_factory=dict_row,
        options='-c statement_timeout=5000 -c lock_timeout=3000' +
        (' -c default_transaction_read_only=on' if not write else ''),
    )


def query(sql, params=()):
    with connect() as conn:
        return conn.execute(sql, params).fetchall()


def execute(sql, params=()):
    with connect(write=True) as conn:
        return conn.execute(sql, params).rowcount
