--liquibase formatted sql

--changeset PhamPhucThien:20261106090000-create-table-users
--comment: Tài khoản đăng nhập (BR-8.1 → 8.3). Nơi duy nhất giữ email/password_hash.
--preconditions onFail:MARK_RAN
--precondition-sql-check expectedResult:0 SELECT count(*) FROM information_schema.tables WHERE table_schema = current_schema() AND table_name = 'users'
CREATE TABLE users (
    id                  uuid         NOT NULL,
    email               varchar(255) NOT NULL,
    password_hash       varchar(255) NOT NULL,
    role                varchar(20)  NOT NULL,
    business_profile_id uuid,
    koc_profile_id      uuid,
    status              varchar(20)  NOT NULL DEFAULT 'active',
    created_at  timestamptz NOT NULL DEFAULT now(),
    created_by  uuid,
    updated_at  timestamptz NOT NULL DEFAULT now(),
    updated_by  uuid,
    CONSTRAINT pk_users PRIMARY KEY (id),
    CONSTRAINT uk_users_email UNIQUE (email),
    CONSTRAINT uk_users_koc_profile_id UNIQUE (koc_profile_id),
    CONSTRAINT ck_users_role CHECK (role IN ('admin', 'moderator', 'business', 'koc')),
    CONSTRAINT ck_users_status CHECK (status IN ('active', 'locked', 'banned')),
    CONSTRAINT ck_users_business_profile CHECK (business_profile_id IS NULL OR role = 'business'),
    CONSTRAINT ck_users_koc_profile CHECK (koc_profile_id IS NULL OR role = 'koc')
);
CREATE INDEX idx_users_business_profile_id ON users (business_profile_id);
COMMENT ON COLUMN users.business_profile_id IS 'business-service.business_profiles.id (không FK)';
COMMENT ON COLUMN users.koc_profile_id IS 'koc-service.koc_profiles.id (không FK)';
COMMENT ON COLUMN users.created_by IS 'identity.users.id, null = system';
COMMENT ON COLUMN users.updated_by IS 'identity.users.id, null = system';
--rollback DROP TABLE users;
