"""Ponto de arranque da imagem da sessão 13 a partir dos fontes SmartTasks."""
import uvicorn

if __name__ == "__main__":
    uvicorn.run("app.main:app", host="0.0.0.0", port=8000)
