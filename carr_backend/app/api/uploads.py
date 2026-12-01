from fastapi import APIRouter, Depends, HTTPException, Request, UploadFile, File
from jose import JWTError, jwt

from app.api.auth import oauth2_scheme
from app.config import settings
from app.models import Admin, Customer, Driver
from app.services.uploads import save_image_upload

router = APIRouter(prefix="/files", tags=["uploads"])


async def get_current_user_any(token: str = Depends(oauth2_scheme)):
    credentials_exception = HTTPException(
        status_code=401,
        detail="Invalid authentication",
        headers={"WWW-Authenticate": "Bearer"},
    )
    try:
        payload = jwt.decode(token, settings.SECRET_KEY, algorithms=[settings.ALGORITHM])
    except JWTError:
        raise credentials_exception
    user_type = payload.get("type")
    email = payload.get("sub")
    if email is None:
        raise credentials_exception
    if user_type == "customer":
        user = await Customer.find_one(Customer.email == email)
    elif user_type == "driver":
        user = await Driver.find_one(Driver.email == email)
    elif user_type == "admin":
        user = await Admin.find_one(Admin.email == email)
        if user is not None and not user.is_active:
            raise HTTPException(status_code=403, detail="Account is disabled")
    else:
        raise credentials_exception
    if user is None:
        raise credentials_exception
    return user


@router.post("/image")
async def upload_image(
    request: Request,
    file: UploadFile = File(...),
    user=Depends(get_current_user_any),
):
    url = await save_image_upload(file, request)
    return {"url": url}
