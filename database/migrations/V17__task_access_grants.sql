-- Просмотр личных задач другим пользователем: явный доступ и ссылка-приглашение.

CREATE TABLE IF NOT EXISTS task_access_grants (
  owner_id INT NOT NULL,
  grantee_id INT NOT NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (owner_id, grantee_id),
  KEY idx_task_access_grantee (grantee_id),
  CONSTRAINT fk_task_access_owner FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_task_access_grantee FOREIGN KEY (grantee_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS task_access_invites (
  owner_id INT NOT NULL PRIMARY KEY,
  token VARCHAR(64) NOT NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_task_access_invite_owner FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE CASCADE,
  UNIQUE KEY uq_task_access_invite_token (token)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
