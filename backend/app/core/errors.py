class DomainError(Exception):
    def __init__(self, status: int, message: str):
        super().__init__(message)
        self.status = status
        self.message = message


def require(condition, message, status=400):
    if not condition:
        raise DomainError(status, message)

