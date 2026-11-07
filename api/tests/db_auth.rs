mod common;

use api::{
    auth::UserRole,
    db::auth::{AuthDbError, find_by_id, find_by_username, has_role},
};
use common::database;

#[tokio::test]
async fn user_queries_return_matching_records_and_none_for_missing_keys() {
    let pool = database().await;
    sqlx::query("INSERT INTO Usuario (uuid, Usuario, Contrasena) VALUES (?, ?, ?)")
        .bind("admin-id")
        .bind("admin")
        .bind("stored-hash")
        .execute(&pool)
        .await
        .expect("user should be inserted");

    let by_name = find_by_username(&pool, "admin")
        .await
        .expect("query should succeed")
        .expect("user should exist");
    assert_eq!(by_name.id, "admin-id");
    assert_eq!(by_name.password_hash, "stored-hash");
    assert!(
        find_by_username(&pool, "missing")
            .await
            .expect("query should succeed")
            .is_none()
    );

    assert_eq!(
        find_by_id(&pool, "admin-id")
            .await
            .expect("query should succeed")
            .expect("user should exist")
            .username,
        "admin"
    );
    assert!(
        find_by_id(&pool, "missing")
            .await
            .expect("query should succeed")
            .is_none()
    );
}

#[tokio::test]
async fn database_errors_are_propagated_for_missing_tables() {
    let pool = database().await;
    sqlx::query("DROP TABLE Usuario")
        .execute(&pool)
        .await
        .expect("table should be dropped");
    sqlx::query("DROP TABLE Administrador")
        .execute(&pool)
        .await
        .expect("role table should be dropped");
    assert!(matches!(
        find_by_username(&pool, "admin").await,
        Err(AuthDbError::Database(_))
    ));
    assert!(matches!(
        find_by_id(&pool, "admin-id").await,
        Err(AuthDbError::Database(_))
    ));
    assert!(matches!(
        has_role(&pool, "admin-id", UserRole::Admin).await,
        Err(AuthDbError::Database(_))
    ));
}

#[tokio::test]
async fn role_lookup_handles_each_role_and_users_without_a_role() {
    let pool = database().await;
    for (id, username) in [
        ("admin-id", "admin"),
        ("teacher-id", "teacher"),
        ("family-id", "family"),
        ("student-id", "student"),
    ] {
        sqlx::query("INSERT INTO Usuario (uuid, Usuario, Contrasena) VALUES (?, ?, ?)")
            .bind(id)
            .bind(username)
            .bind("hash")
            .execute(&pool)
            .await
            .expect("user should be inserted");
    }
    for (id, username, role) in [
        ("admin-id", "admin", "Administrador"),
        ("teacher-id", "teacher", "Profesor"),
        ("family-id", "family", "Familiar"),
    ] {
        sqlx::query("INSERT INTO Tutor (idTutor, Usuario) VALUES (?, ?)")
            .bind(id)
            .bind(username)
            .execute(&pool)
            .await
            .expect("tutor should be inserted");
        sqlx::query(&format!("INSERT INTO {role} (idTutor) VALUES (?)"))
            .bind(id)
            .execute(&pool)
            .await
            .expect("tutor role should be inserted");
    }
    sqlx::query("INSERT INTO Alumno (idAlum, Usuario) VALUES (?, ?)")
        .bind("student-id")
        .bind("student")
        .execute(&pool)
        .await
        .expect("student role should be inserted");
    sqlx::query("INSERT INTO Usuario (uuid, Usuario, Contrasena) VALUES ('none', 'none', 'hash')")
        .execute(&pool)
        .await
        .expect("roleless user should be inserted");

    for (id, role) in [
        ("admin-id", UserRole::Admin),
        ("teacher-id", UserRole::Profesor),
        ("family-id", UserRole::Familiar),
        ("student-id", UserRole::Alumno),
    ] {
        assert!(
            has_role(&pool, id, role)
                .await
                .expect("role query should succeed")
        );
        assert!(
            !has_role(&pool, "none", role)
                .await
                .expect("role query should succeed")
        );
    }
}
