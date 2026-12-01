"""Rutas HTTP de mapo_core, un APIRouter por dominio; `server.py` solo las monta.

Lo pesado de CPU (OR-Tools, Voronoi, coloreado) corre con asyncio.to_thread:
dentro de un `async def` bloquearia el event loop para todas las peticiones."""
