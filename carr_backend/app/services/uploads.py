from pathlib import Path
from uuid import uuid4
from urllib.parse import urljoin

from fastapi import HTTPException, UploadFile

UPLOAD_DIR = Path(__file__).resolve().parents[2] / "uploads"
_ALLOWED_EXT = {".jpg", ".jpeg", ".png", ".webp", ".gif"}
_MAX_BYTES = 5 * 1024 * 1024


def _base_url(request) -> str:
    return str(request.base_url).rstrip("/")


async def save_image_upload(file: UploadFile, request=None) -> str:
    content_type = file.content_type or ""
    if not content_type.startswith("image/"):
        raise HTTPException(status_code=400, detail="Only image files are allowed")
    content = await file.read()
    if len(content) > _MAX_BYTES:
        raise HTTPException(status_code=400, detail="Image must be under 5 MB")
    suffix = Path(file.filename or "").suffix.lower() or ".jpg"
    if suffix not in _ALLOWED_EXT:
        suffix = ".jpg"
    UPLOAD_DIR.mkdir(parents=True, exist_ok=True)
    name = f"{uuid4().hex}{suffix}"
    (UPLOAD_DIR / name).write_bytes(content)
    path = f"/uploads/{name}"
    if request is not None:
        return f"{_base_url(request)}{path}"
    return path
