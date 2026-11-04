use serde::Deserialize;
use utoipa::ToSchema;

#[derive(Debug, Deserialize, ToSchema)]
pub struct AssignStudentRequest {
    pub student_id: String,
    pub tutor_id: String,
}
