ALTER TABLE queue_settings
  ADD COLUMN fixed_status_panels BOOLEAN NOT NULL DEFAULT FALSE
  AFTER deadline_reminder_hours;
