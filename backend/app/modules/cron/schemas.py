from pydantic import BaseModel, ConfigDict


class CronGenerateDosesResponse(BaseModel):
    users_processed: int
    doses_created: int
    run_at: str

    model_config = ConfigDict(extra="ignore")
