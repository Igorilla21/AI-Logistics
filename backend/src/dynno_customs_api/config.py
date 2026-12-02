from pathlib import Path
import sys
from typing import Literal

from pydantic_settings import BaseSettings, SettingsConfigDict
from pydantic import Field, SecretStr


def _root_dir() -> Path:
    if getattr(sys, "frozen", False) and hasattr(sys, "_MEIPASS"):
        return Path(sys._MEIPASS)  # type: ignore[attr-defined]
    return Path(__file__).resolve().parents[3]


ROOT_DIR = _root_dir()
SCHEMAS_DIR = ROOT_DIR / "schemas"
TEMP_DIR = ROOT_DIR / ".tmp"
UPLOADS_DIR = ROOT_DIR / "uploads"
OCR_TEMP_DIR = TEMP_DIR / "ocr"
OCR_OUTPUT_DIR = ROOT_DIR / "storage" / "ocr"
DEFAULT_DATABASE_PATH = ROOT_DIR / "storage" / "dynno_customs.db"
DEFAULT_TESSERACT_CMD = Path(r"C:\Program Files\Tesseract-OCR\tesseract.exe")
if not DEFAULT_TESSERACT_CMD.exists():
    DEFAULT_TESSERACT_CMD = Path("tesseract")


class Settings(BaseSettings):
    app_name: str = "Dynno Customs API"
    app_env: str = "development"
    app_version: str = "0.1.0"
    api_prefix: str = "/api"
    allowed_origins: list[str] = ["http://localhost:5173", "http://127.0.0.1:5173"]
    schemas_dir: Path = SCHEMAS_DIR
    frontend_static_dir: Path | None = None
    temp_dir: Path = TEMP_DIR
    uploads_dir: Path = UPLOADS_DIR
    ocr_temp_dir: Path = OCR_TEMP_DIR
    ocr_output_dir: Path = OCR_OUTPUT_DIR
    database_url: str = f"sqlite+pysqlite:///{DEFAULT_DATABASE_PATH.as_posix()}"
    database_echo: bool = False
    auth_token_ttl_hours: int = 168
    auth_open_registration: bool = True
    tesseract_cmd: Path | str = DEFAULT_TESSERACT_CMD
    ocr_provider: str = "tesseract"
    ocr_langs: str = "eng+rus"
    ocr_pdf_dpi: int = 300
    ai_mode: Literal["disabled", "on_demand"] = "disabled"
    ai_pack_dir: Path | None = None
    ai_local_port: int = Field(default=8091, ge=1024, le=65535)
    ai_local_token: SecretStr | None = None
    ai_model_id: str = Field(default="", max_length=200)
    ai_timeout_seconds: float = Field(default=30, ge=1, le=60)

    model_config = SettingsConfigDict(
        env_prefix="DYNNO_",
        env_file=".env",
        extra="ignore",
    )


settings = Settings()
