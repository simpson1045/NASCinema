import asyncio
from sqlalchemy import text
from app.db import engine

async def go():
    async with engine.begin() as c:
        r = await c.execute(text("DELETE FROM media_files WHERE path LIKE '%NorthsideNAS%'"))
        print("deleted stale media_files:", r.rowcount)

asyncio.run(go())
