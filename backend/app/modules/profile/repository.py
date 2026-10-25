from app.modules.auth.repository import UserRepository, get_user_repository

ProfileRepository = UserRepository
get_profile_repository = get_user_repository

__all__ = ["ProfileRepository", "get_profile_repository"]
