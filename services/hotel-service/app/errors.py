from fastapi import HTTPException
from pydantic import BaseModel


class ServiceError(HTTPException):
    def __init__(self, status: int, code: str, message: str):
        super().__init__(status, message)
        self.code = code


class ErrorDetail(BaseModel):
    code: str
    message: str
    status: int


class ErrorResponse(BaseModel):
    error: ErrorDetail


def responses(*statuses):
    descriptions = {
        401: "Требуется действительный токен",
        403: "Недостаточно прав",
        404: "Объект не найден",
        409: "Конфликт доступности или состояния брони",
        413: "Файл слишком большой",
        415: "Неподдерживаемый формат файла",
        422: "Ошибка валидации",
    }
    result = {
        s: {"description": descriptions[s], "model": ErrorResponse} for s in statuses
    }
    if 409 in result:
        result[409]["content"] = {
            "application/json": {
                "example": {
                    "error": {
                        "code": "AVAILABILITY_CONFLICT",
                        "message": descriptions[409],
                        "status": 409,
                    }
                }
            }
        }
    return result
