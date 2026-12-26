-- Database: GharKharcha
-- PostgreSQL schema

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- 1. Address
CREATE TABLE address (
    id      SERIAL PRIMARY KEY,
    city    VARCHAR(100) NOT NULL,
    state   VARCHAR(100) NOT NULL,
    country VARCHAR(100) NOT NULL DEFAULT 'Nepal'
);

-- 2. Users
CREATE TABLE users (
    guid          UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    name          VARCHAR(120) NOT NULL,
    email         VARCHAR(255) NOT NULL UNIQUE,
    password_hash TEXT         NOT NULL,
    date_created  TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    address_id    INT          REFERENCES address(id) ON DELETE SET NULL
);

-- 3. Household
CREATE TABLE household (
    guid          UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
    name          VARCHAR(120) NOT NULL,
    created_by_id UUID         NOT NULL REFERENCES users(guid),
    created_at    TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- 4. Household Members
CREATE TABLE household_member (
    id           SERIAL      PRIMARY KEY,
    household_id UUID        NOT NULL REFERENCES household(guid) ON DELETE CASCADE,
    user_id      UUID        NOT NULL REFERENCES users(guid)     ON DELETE CASCADE,
    member_role  VARCHAR(20) NOT NULL DEFAULT 'MEMBER'
                     CHECK (member_role IN ('ADMIN', 'MEMBER')),
    joined_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_household_member UNIQUE (household_id, user_id)
);

-- 5. Categories
CREATE TABLE category (
    id   SERIAL      PRIMARY KEY,
    type VARCHAR(80) NOT NULL UNIQUE
);

-- 6. Category Keywords
CREATE TABLE category_keywords (
    id          SERIAL       PRIMARY KEY,
    category_id INT          NOT NULL REFERENCES category(id) ON DELETE CASCADE,
    keyword     VARCHAR(100) NOT NULL,
    lang_script VARCHAR(20)  NOT NULL DEFAULT 'ROMAN'
                     CHECK (lang_script IN ('ROMAN', 'DEVANAGARI', 'ENGLISH')),
    CONSTRAINT uq_category_keyword UNIQUE (category_id, keyword)
);

-- 7. Expenses
CREATE TABLE expenses (
    id           BIGSERIAL       PRIMARY KEY,
    amount       NUMERIC(12, 2)  NOT NULL CHECK (amount > 0),
    remark       TEXT,
    scope        VARCHAR(15)     NOT NULL CHECK (scope IN ('PERSONAL', 'SHARED')),
    input_source VARCHAR(15)     NOT NULL DEFAULT 'MANUAL'
                     CHECK (input_source IN ('MANUAL', 'VOICE', 'OCR')),
    expense_date DATE            NOT NULL DEFAULT CURRENT_DATE,
    user_id      UUID            NOT NULL REFERENCES users(guid),
    household_id UUID            REFERENCES household(guid) ON DELETE CASCADE,
    category_id  INT             NOT NULL REFERENCES category(id),
    created_at   TIMESTAMPTZ     NOT NULL DEFAULT NOW(),

    CONSTRAINT chk_expense_scope_household CHECK (
        (scope = 'PERSONAL' AND household_id IS NULL) OR
        (scope = 'SHARED'   AND household_id IS NOT NULL)
    ),

    CONSTRAINT fk_expense_household_member
        FOREIGN KEY (household_id, user_id)
        REFERENCES household_member(household_id, user_id)
);

-- 8. Budgets
CREATE TABLE budgets (
    id           SERIAL         PRIMARY KEY,
    limit_amount NUMERIC(12, 2) NOT NULL CHECK (limit_amount > 0),
    budget_month DATE           NOT NULL CHECK (EXTRACT(DAY FROM budget_month) = 1),
    scope        VARCHAR(15)    NOT NULL CHECK (scope IN ('PERSONAL', 'SHARED')),
    user_id      UUID           REFERENCES users(guid)      ON DELETE CASCADE,
    household_id UUID           REFERENCES household(guid)  ON DELETE CASCADE,
    category_id  INT            NOT NULL REFERENCES category(id),

    CONSTRAINT chk_budget_scope_owner CHECK (
        (scope = 'PERSONAL' AND user_id IS NOT NULL AND household_id IS NULL) OR
        (scope = 'SHARED'   AND user_id IS NULL     AND household_id IS NOT NULL)
    )
);

CREATE UNIQUE INDEX uq_personal_budget
    ON budgets (user_id, category_id, budget_month)
    WHERE scope = 'PERSONAL';

CREATE UNIQUE INDEX uq_shared_budget
    ON budgets (household_id, category_id, budget_month)
    WHERE scope = 'SHARED';

-- 9. ML Insights
CREATE TABLE ml_insights (
    id               BIGSERIAL      PRIMARY KEY,
    insight_type     VARCHAR(30)    NOT NULL CHECK (
                         insight_type IN (
                             'BUDGET_WARNING',
                             'SPENDING_SPIKE',
                             'HIGH_SPENDING_CATEGORY',
                             'BUDGET_WITHIN_LIMIT'
                         )
                     ),
    message          TEXT           NOT NULL,
    predicted_amount NUMERIC(12, 2) NOT NULL CHECK (predicted_amount >= 0),
    period_start     DATE           NOT NULL,
    period_end       DATE           NOT NULL CHECK (period_end >= period_start),
    model_version    VARCHAR(30)    NOT NULL,
    scope            VARCHAR(15)    NOT NULL CHECK (scope IN ('PERSONAL', 'SHARED')),
    user_id          UUID           REFERENCES users(guid)     ON DELETE CASCADE,
    household_id     UUID           REFERENCES household(guid) ON DELETE CASCADE,
    category_id      INT            REFERENCES category(id),
    generated_at     TIMESTAMPTZ    NOT NULL DEFAULT NOW(),

    CONSTRAINT chk_insight_scope_owner CHECK (
        (scope = 'PERSONAL' AND user_id IS NOT NULL AND household_id IS NULL) OR
        (scope = 'SHARED'   AND user_id IS NULL     AND household_id IS NOT NULL)
    )
);

-- 10. Tasks
CREATE TABLE tasks (
    id           BIGSERIAL    PRIMARY KEY,
    household_id UUID         NOT NULL REFERENCES household(guid) ON DELETE CASCADE,
    assigned_to  UUID         REFERENCES users(guid) ON DELETE SET NULL,
    created_by   UUID         NOT NULL REFERENCES users(guid),
    title        VARCHAR(150) NOT NULL,
    due_date     DATE,
    is_completed BOOLEAN      NOT NULL DEFAULT FALSE,
    created_at   TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- 11. Notifications
CREATE TABLE notifications (
    id         BIGSERIAL    PRIMARY KEY,
    user_id    UUID         NOT NULL REFERENCES users(guid) ON DELETE CASCADE,
    title      VARCHAR(150) NOT NULL,
    body       TEXT         NOT NULL,
    is_read    BOOLEAN      NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- Indexes
CREATE INDEX idx_expenses_user_date      ON expenses   (user_id,     expense_date);
CREATE INDEX idx_expenses_household_date ON expenses   (household_id, expense_date) WHERE household_id IS NOT NULL;
CREATE INDEX idx_insights_period         ON ml_insights(period_start, period_end);
