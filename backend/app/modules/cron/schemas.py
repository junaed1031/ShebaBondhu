from pydantic import BaseModel, ConfigDict


class CronGenerateDosesResponse(BaseModel):
    users_processed: int
    doses_created: int
    run_at: str

    model_config = ConfigDict(extra="ignore")


class CronMissedDosesResponse(BaseModel):
    doses_marked_missed: int
    patients_alerted: int
    alerts_failed: int
    skipped_no_guardians: int
    prealerts_sent: int = 0

    model_config = ConfigDict(extra="ignore")
