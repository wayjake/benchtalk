CREATE TABLE `device_push_tokens` (
	`id` text PRIMARY KEY NOT NULL,
	`user_id` text NOT NULL,
	`session_id` text NOT NULL,
	`platform` text NOT NULL,
	`token` text NOT NULL,
	`environment` text NOT NULL,
	`created_at` text DEFAULT CURRENT_TIMESTAMP NOT NULL,
	`updated_at` text DEFAULT CURRENT_TIMESTAMP NOT NULL,
	FOREIGN KEY (`user_id`) REFERENCES `users`(`id`) ON UPDATE no action ON DELETE no action,
	FOREIGN KEY (`session_id`) REFERENCES `api_sessions`(`id`) ON UPDATE no action ON DELETE no action
);
--> statement-breakpoint
CREATE UNIQUE INDEX `device_push_tokens_token_unique` ON `device_push_tokens` (`token`);--> statement-breakpoint
CREATE INDEX `device_push_tokens_user_idx` ON `device_push_tokens` (`user_id`);--> statement-breakpoint
CREATE INDEX `device_push_tokens_session_idx` ON `device_push_tokens` (`session_id`);