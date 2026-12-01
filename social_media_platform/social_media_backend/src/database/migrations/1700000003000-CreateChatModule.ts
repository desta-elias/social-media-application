import { MigrationInterface, QueryRunner } from 'typeorm';

export class CreateChatModule1700000003000 implements MigrationInterface {
  name = 'CreateChatModule1700000003000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(
      `ALTER TYPE "notification_type_enum" ADD VALUE IF NOT EXISTS 'NEW_MESSAGE'`,
    );

    await queryRunner.query(
      `CREATE TYPE "conversation_type_enum" AS ENUM('DIRECT', 'GROUP')`,
    );
    await queryRunner.query(
      `CREATE TYPE "message_type_enum" AS ENUM('TEXT', 'IMAGE', 'VIDEO', 'FILE', 'POST_SHARE', 'SYSTEM')`,
    );
    await queryRunner.query(
      `CREATE TYPE "message_delivery_status_enum" AS ENUM('SENT', 'DELIVERED', 'READ')`,
    );
    await queryRunner.query(
      `CREATE TYPE "chat_attachment_media_type_enum" AS ENUM('IMAGE', 'VIDEO', 'FILE')`,
    );

    await queryRunner.query(`
      CREATE TABLE "conversations" (
        "id" uuid NOT NULL DEFAULT uuid_generate_v4(),
        "type" "conversation_type_enum" NOT NULL DEFAULT 'DIRECT',
        "direct_key" character varying(100),
        "title" character varying(120),
        "image_url" text,
        "created_by" uuid,
        "last_message_id" uuid,
        "created_at" TIMESTAMPTZ NOT NULL DEFAULT now(),
        "updated_at" TIMESTAMPTZ NOT NULL DEFAULT now(),
        CONSTRAINT "PK_conversations_id" PRIMARY KEY ("id"),
        CONSTRAINT "FK_conversations_created_by" FOREIGN KEY ("created_by") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE NO ACTION
      )
    `);
    await queryRunner.query(
      `CREATE UNIQUE INDEX "idx_conversations_direct_key" ON "conversations" ("direct_key") WHERE "direct_key" IS NOT NULL`,
    );
    await queryRunner.query(
      `CREATE INDEX "idx_conversations_last_message_id" ON "conversations" ("last_message_id")`,
    );
    await queryRunner.query(
      `CREATE INDEX "idx_conversations_updated_at" ON "conversations" ("updated_at" DESC)`,
    );

    await queryRunner.query(`
      CREATE TABLE "conversation_participants" (
        "id" uuid NOT NULL DEFAULT uuid_generate_v4(),
        "conversation_id" uuid NOT NULL,
        "user_id" uuid NOT NULL,
        "joined_at" TIMESTAMPTZ NOT NULL DEFAULT now(),
        "last_read_message_id" uuid,
        "last_read_at" TIMESTAMPTZ,
        "last_delivered_at" TIMESTAMPTZ,
        "is_muted" boolean NOT NULL DEFAULT false,
        "is_archived" boolean NOT NULL DEFAULT false,
        "is_deleted" boolean NOT NULL DEFAULT false,
        CONSTRAINT "PK_conversation_participants_id" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_conversation_participants_conv_user" UNIQUE ("conversation_id", "user_id"),
        CONSTRAINT "FK_conv_participants_conversation_id" FOREIGN KEY ("conversation_id") REFERENCES "conversations"("id") ON DELETE CASCADE ON UPDATE NO ACTION,
        CONSTRAINT "FK_conv_participants_user_id" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION
      )
    `);
    await queryRunner.query(
      `CREATE INDEX "idx_conv_participants_conversation_id" ON "conversation_participants" ("conversation_id")`,
    );
    await queryRunner.query(
      `CREATE INDEX "idx_conv_participants_user_id" ON "conversation_participants" ("user_id")`,
    );

    await queryRunner.query(`
      CREATE TABLE "messages" (
        "id" uuid NOT NULL DEFAULT uuid_generate_v4(),
        "conversation_id" uuid NOT NULL,
        "sender_id" uuid NOT NULL,
        "client_message_id" character varying(100),
        "type" "message_type_enum" NOT NULL DEFAULT 'TEXT',
        "content" text,
        "status" "message_delivery_status_enum" NOT NULL DEFAULT 'SENT',
        "delivered_at" TIMESTAMPTZ,
        "read_at" TIMESTAMPTZ,
        "shared_post_id" uuid,
        "reply_to_message_id" uuid,
        "created_at" TIMESTAMPTZ NOT NULL DEFAULT now(),
        "updated_at" TIMESTAMPTZ NOT NULL DEFAULT now(),
        "edited_at" TIMESTAMPTZ,
        "deleted_at" TIMESTAMPTZ,
        CONSTRAINT "PK_messages_id" PRIMARY KEY ("id"),
        CONSTRAINT "FK_messages_conversation_id" FOREIGN KEY ("conversation_id") REFERENCES "conversations"("id") ON DELETE CASCADE ON UPDATE NO ACTION,
        CONSTRAINT "FK_messages_sender_id" FOREIGN KEY ("sender_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION,
        CONSTRAINT "FK_messages_shared_post_id" FOREIGN KEY ("shared_post_id") REFERENCES "posts"("id") ON DELETE SET NULL ON UPDATE NO ACTION,
        CONSTRAINT "FK_messages_reply_to_message_id" FOREIGN KEY ("reply_to_message_id") REFERENCES "messages"("id") ON DELETE SET NULL ON UPDATE NO ACTION
      )
    `);
    await queryRunner.query(
      `CREATE INDEX "idx_messages_conversation_id" ON "messages" ("conversation_id")`,
    );
    await queryRunner.query(
      `CREATE INDEX "idx_messages_sender_id" ON "messages" ("sender_id")`,
    );
    await queryRunner.query(
      `CREATE INDEX "idx_messages_conv_cursor" ON "messages" ("conversation_id", "created_at" DESC, "id" DESC)`,
    );
    await queryRunner.query(
      `CREATE UNIQUE INDEX "idx_messages_idempotency" ON "messages" ("conversation_id", "sender_id", "client_message_id") WHERE "client_message_id" IS NOT NULL`,
    );

    await queryRunner.query(`
      ALTER TABLE "conversations"
      ADD CONSTRAINT "FK_conversations_last_message_id"
      FOREIGN KEY ("last_message_id") REFERENCES "messages"("id") ON DELETE SET NULL ON UPDATE NO ACTION
    `);

    await queryRunner.query(`
      CREATE TABLE "message_attachments" (
        "id" uuid NOT NULL DEFAULT uuid_generate_v4(),
        "message_id" uuid,
        "uploader_id" uuid NOT NULL,
        "media_type" "chat_attachment_media_type_enum" NOT NULL,
        "media_url" text NOT NULL,
        "thumbnail_url" text,
        "storage_key" character varying(500) NOT NULL,
        "file_name" character varying(255) NOT NULL,
        "file_size" bigint NOT NULL,
        "mime_type" character varying(120) NOT NULL,
        "created_at" TIMESTAMPTZ NOT NULL DEFAULT now(),
        CONSTRAINT "PK_message_attachments_id" PRIMARY KEY ("id"),
        CONSTRAINT "FK_message_attachments_message_id" FOREIGN KEY ("message_id") REFERENCES "messages"("id") ON DELETE CASCADE ON UPDATE NO ACTION,
        CONSTRAINT "FK_message_attachments_uploader_id" FOREIGN KEY ("uploader_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION
      )
    `);
    await queryRunner.query(
      `CREATE INDEX "idx_message_attachments_message_id" ON "message_attachments" ("message_id")`,
    );
    await queryRunner.query(
      `CREATE INDEX "idx_message_attachments_uploader_id" ON "message_attachments" ("uploader_id")`,
    );

    await queryRunner.query(`
      CREATE TABLE "message_reactions" (
        "id" uuid NOT NULL DEFAULT uuid_generate_v4(),
        "message_id" uuid NOT NULL,
        "user_id" uuid NOT NULL,
        "emoji" character varying(32) NOT NULL,
        "created_at" TIMESTAMPTZ NOT NULL DEFAULT now(),
        CONSTRAINT "PK_message_reactions_id" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_message_reactions_msg_user_emoji" UNIQUE ("message_id", "user_id", "emoji"),
        CONSTRAINT "FK_message_reactions_message_id" FOREIGN KEY ("message_id") REFERENCES "messages"("id") ON DELETE CASCADE ON UPDATE NO ACTION,
        CONSTRAINT "FK_message_reactions_user_id" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION
      )
    `);
    await queryRunner.query(
      `CREATE INDEX "idx_message_reactions_message_id" ON "message_reactions" ("message_id")`,
    );
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE IF EXISTS "message_reactions"`);
    await queryRunner.query(`DROP TABLE IF EXISTS "message_attachments"`);
    await queryRunner.query(
      `ALTER TABLE "conversations" DROP CONSTRAINT IF EXISTS "FK_conversations_last_message_id"`,
    );
    await queryRunner.query(`DROP TABLE IF EXISTS "messages"`);
    await queryRunner.query(`DROP TABLE IF EXISTS "conversation_participants"`);
    await queryRunner.query(`DROP TABLE IF EXISTS "conversations"`);
    await queryRunner.query(
      `DROP TYPE IF EXISTS "chat_attachment_media_type_enum"`,
    );
    await queryRunner.query(
      `DROP TYPE IF EXISTS "message_delivery_status_enum"`,
    );
    await queryRunner.query(`DROP TYPE IF EXISTS "message_type_enum"`);
    await queryRunner.query(`DROP TYPE IF EXISTS "conversation_type_enum"`);
  }
}
