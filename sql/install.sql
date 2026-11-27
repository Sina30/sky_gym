-- Wird beim Start der Resource auch automatisch angelegt (CREATE TABLE IF NOT EXISTS)

CREATE TABLE IF NOT EXISTS `sky_gym_stations` (
    `id`         INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `type`       VARCHAR(50)  NOT NULL,
    `x`          FLOAT        NOT NULL,
    `y`          FLOAT        NOT NULL,
    `z`          FLOAT        NOT NULL,
    `heading`    FLOAT        NOT NULL DEFAULT 0,
    `created_by` VARCHAR(80)  NULL,
    `created_at` TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`)
);

CREATE TABLE IF NOT EXISTS `sky_gym_players` (
    `identifier`       VARCHAR(80)  NOT NULL,
    `strength`         FLOAT        NOT NULL DEFAULT 0,
    `stamina`          FLOAT        NOT NULL DEFAULT 0,
    `total_reps`       INT UNSIGNED NOT NULL DEFAULT 0,
    `membership_until` INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (`identifier`)
);
