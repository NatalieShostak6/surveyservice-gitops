-- SurveyService — схема бази даних
-- Виконується автоматично при першому старті контейнера postgres
-- (файли з /docker-entrypoint-initdb.d/ запускаються один раз на порожньому томі).

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- Опитування. Володіє сервіс poll-api.
CREATE TABLE IF NOT EXISTS polls (
    id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    question   text        NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    expires_at timestamptz
);

-- Варіанти відповіді. Володіє сервіс poll-api.
CREATE TABLE IF NOT EXISTS options (
    id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    poll_id    uuid NOT NULL REFERENCES polls (id) ON DELETE CASCADE,
    text       text NOT NULL,
    sort_order int  NOT NULL
);

CREATE INDEX IF NOT EXISTS options_poll_id_idx ON options (poll_id, sort_order);

-- Голоси. Володіє сервіс vote-api.
-- Унікальний індекс (poll_id, voter_hash) — головний захист від повторного
-- голосування. Redis лише пришвидшує перевірку, джерелом істини є саме БД.
CREATE TABLE IF NOT EXISTS votes (
    id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    poll_id    uuid NOT NULL REFERENCES polls (id) ON DELETE CASCADE,
    option_id  uuid NOT NULL REFERENCES options (id) ON DELETE CASCADE,
    voter_hash text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT votes_one_per_voter UNIQUE (poll_id, voter_hash)
);

CREATE INDEX IF NOT EXISTS votes_poll_option_idx ON votes (poll_id, option_id);

-- Демонстраційні дані, щоб після `docker compose up` одразу було що показати.
INSERT INTO polls (id, question)
VALUES ('11111111-1111-1111-1111-111111111111', 'Який CI/CD-інструмент вам зручніший?')
ON CONFLICT (id) DO NOTHING;

INSERT INTO options (poll_id, text, sort_order)
SELECT '11111111-1111-1111-1111-111111111111', t, i
FROM unnest(ARRAY['GitHub Actions', 'GitLab CI/CD', 'Jenkins', 'TeamCity']) WITH ORDINALITY AS a(t, i)
WHERE NOT EXISTS (
    SELECT 1 FROM options WHERE poll_id = '11111111-1111-1111-1111-111111111111'
);
