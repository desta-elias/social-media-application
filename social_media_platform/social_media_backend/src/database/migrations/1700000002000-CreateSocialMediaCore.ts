import { MigrationInterface, QueryRunner } from 'typeorm';

export class CreateSocialMediaCore1700000002000 implements MigrationInterface {
  name = 'CreateSocialMediaCore1700000002000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(
      `ALTER TABLE "profiles" ADD COLUMN "is_private" boolean NOT NULL DEFAULT false`,
    );

    await queryRunner.query(
      `CREATE TYPE "post_visibility_enum" AS ENUM('PUBLIC', 'FOLLOWERS', 'PRIVATE')`,
    );
    await queryRunner.query(`
      CREATE TABLE "posts" (
        "id" uuid NOT NULL DEFAULT uuid_generate_v4(),
        "user_id" uuid NOT NULL,
        "caption" text,
        "visibility" "post_visibility_enum" NOT NULL DEFAULT 'PUBLIC',
        "comments_enabled" boolean NOT NULL DEFAULT true,
        "created_at" TIMESTAMPTZ NOT NULL DEFAULT now(),
        "updated_at" TIMESTAMPTZ NOT NULL DEFAULT now(),
        "deleted_at" TIMESTAMPTZ,
        CONSTRAINT "PK_posts_id" PRIMARY KEY ("id"),
        CONSTRAINT "FK_posts_user_id" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION
      )
    `);
    await queryRunner.query(
      `CREATE INDEX "idx_posts_user_id" ON "posts" ("user_id")`,
    );
    await queryRunner.query(
      `CREATE INDEX "idx_posts_cursor" ON "posts" ("created_at" DESC, "id" DESC)`,
    );

    await queryRunner.query(
      `CREATE TYPE "media_type_enum" AS ENUM('IMAGE', 'VIDEO')`,
    );
    await queryRunner.query(`
      CREATE TABLE "post_media" (
        "id" uuid NOT NULL DEFAULT uuid_generate_v4(),
        "owner_id" uuid NOT NULL,
        "post_id" uuid,
        "media_type" "media_type_enum" NOT NULL,
        "media_url" text NOT NULL,
        "thumbnail_url" text,
        "storage_key" character varying(500),
        "mime_type" character varying(120),
        "display_order" integer NOT NULL DEFAULT 0,
        "width" integer,
        "height" integer,
        "file_size" bigint,
        "created_at" TIMESTAMPTZ NOT NULL DEFAULT now(),
        CONSTRAINT "PK_post_media_id" PRIMARY KEY ("id"),
        CONSTRAINT "FK_post_media_owner_id" FOREIGN KEY ("owner_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION,
        CONSTRAINT "FK_post_media_post_id" FOREIGN KEY ("post_id") REFERENCES "posts"("id") ON DELETE CASCADE ON UPDATE NO ACTION
      )
    `);
    await queryRunner.query(
      `CREATE INDEX "idx_post_media_owner_id" ON "post_media" ("owner_id")`,
    );
    await queryRunner.query(
      `CREATE INDEX "idx_post_media_post_id" ON "post_media" ("post_id")`,
    );

    await queryRunner.query(`
      CREATE TABLE "likes" (
        "id" uuid NOT NULL DEFAULT uuid_generate_v4(),
        "user_id" uuid NOT NULL,
        "post_id" uuid NOT NULL,
        "created_at" TIMESTAMPTZ NOT NULL DEFAULT now(),
        CONSTRAINT "PK_likes_id" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_likes_user_post" UNIQUE ("user_id", "post_id"),
        CONSTRAINT "FK_likes_user_id" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION,
        CONSTRAINT "FK_likes_post_id" FOREIGN KEY ("post_id") REFERENCES "posts"("id") ON DELETE CASCADE ON UPDATE NO ACTION
      )
    `);
    await queryRunner.query(
      `CREATE INDEX "idx_likes_user_id" ON "likes" ("user_id")`,
    );
    await queryRunner.query(
      `CREATE INDEX "idx_likes_post_id" ON "likes" ("post_id")`,
    );

    await queryRunner.query(`
      CREATE TABLE "comments" (
        "id" uuid NOT NULL DEFAULT uuid_generate_v4(),
        "user_id" uuid NOT NULL,
        "post_id" uuid NOT NULL,
        "parent_comment_id" uuid,
        "content" text NOT NULL,
        "created_at" TIMESTAMPTZ NOT NULL DEFAULT now(),
        "updated_at" TIMESTAMPTZ NOT NULL DEFAULT now(),
        "deleted_at" TIMESTAMPTZ,
        CONSTRAINT "PK_comments_id" PRIMARY KEY ("id"),
        CONSTRAINT "FK_comments_user_id" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION,
        CONSTRAINT "FK_comments_post_id" FOREIGN KEY ("post_id") REFERENCES "posts"("id") ON DELETE CASCADE ON UPDATE NO ACTION,
        CONSTRAINT "FK_comments_parent_id" FOREIGN KEY ("parent_comment_id") REFERENCES "comments"("id") ON DELETE CASCADE ON UPDATE NO ACTION
      )
    `);
    await queryRunner.query(
      `CREATE INDEX "idx_comments_user_id" ON "comments" ("user_id")`,
    );
    await queryRunner.query(
      `CREATE INDEX "idx_comments_post_id" ON "comments" ("post_id")`,
    );
    await queryRunner.query(
      `CREATE INDEX "idx_comments_parent_id" ON "comments" ("parent_comment_id")`,
    );

    await queryRunner.query(
      `CREATE TYPE "follow_status_enum" AS ENUM('PENDING', 'ACCEPTED')`,
    );
    await queryRunner.query(`
      CREATE TABLE "follows" (
        "id" uuid NOT NULL DEFAULT uuid_generate_v4(),
        "follower_id" uuid NOT NULL,
        "following_id" uuid NOT NULL,
        "status" "follow_status_enum" NOT NULL DEFAULT 'ACCEPTED',
        "created_at" TIMESTAMPTZ NOT NULL DEFAULT now(),
        CONSTRAINT "PK_follows_id" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_follows_follower_following" UNIQUE ("follower_id", "following_id"),
        CONSTRAINT "CHK_follows_no_self_follow" CHECK ("follower_id" <> "following_id"),
        CONSTRAINT "FK_follows_follower_id" FOREIGN KEY ("follower_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION,
        CONSTRAINT "FK_follows_following_id" FOREIGN KEY ("following_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION
      )
    `);
    await queryRunner.query(
      `CREATE INDEX "idx_follows_follower_id" ON "follows" ("follower_id")`,
    );
    await queryRunner.query(
      `CREATE INDEX "idx_follows_following_id" ON "follows" ("following_id")`,
    );

    await queryRunner.query(`
      CREATE TABLE "bookmarks" (
        "id" uuid NOT NULL DEFAULT uuid_generate_v4(),
        "user_id" uuid NOT NULL,
        "post_id" uuid NOT NULL,
        "created_at" TIMESTAMPTZ NOT NULL DEFAULT now(),
        CONSTRAINT "PK_bookmarks_id" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_bookmarks_user_post" UNIQUE ("user_id", "post_id"),
        CONSTRAINT "FK_bookmarks_user_id" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION,
        CONSTRAINT "FK_bookmarks_post_id" FOREIGN KEY ("post_id") REFERENCES "posts"("id") ON DELETE CASCADE ON UPDATE NO ACTION
      )
    `);
    await queryRunner.query(
      `CREATE INDEX "idx_bookmarks_user_id" ON "bookmarks" ("user_id")`,
    );
    await queryRunner.query(
      `CREATE INDEX "idx_bookmarks_post_id" ON "bookmarks" ("post_id")`,
    );

    await queryRunner.query(`
      CREATE TYPE "notification_type_enum" AS ENUM(
        'NEW_FOLLOW',
        'FOLLOW_REQUEST',
        'FOLLOW_REQUEST_ACCEPTED',
        'POST_LIKE',
        'POST_COMMENT',
        'COMMENT_REPLY'
      )
    `);
    await queryRunner.query(`
      CREATE TABLE "notifications" (
        "id" uuid NOT NULL DEFAULT uuid_generate_v4(),
        "recipient_id" uuid NOT NULL,
        "actor_id" uuid NOT NULL,
        "type" "notification_type_enum" NOT NULL,
        "entity_id" uuid,
        "message" text,
        "is_read" boolean NOT NULL DEFAULT false,
        "created_at" TIMESTAMPTZ NOT NULL DEFAULT now(),
        CONSTRAINT "PK_notifications_id" PRIMARY KEY ("id"),
        CONSTRAINT "FK_notifications_recipient_id" FOREIGN KEY ("recipient_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION,
        CONSTRAINT "FK_notifications_actor_id" FOREIGN KEY ("actor_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE NO ACTION
      )
    `);
    await queryRunner.query(
      `CREATE INDEX "idx_notifications_recipient_id" ON "notifications" ("recipient_id")`,
    );
    await queryRunner.query(
      `CREATE INDEX "idx_notifications_recipient_read_created" ON "notifications" ("recipient_id", "is_read", "created_at" DESC)`,
    );
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(
      `DROP INDEX "idx_notifications_recipient_read_created"`,
    );
    await queryRunner.query(`DROP INDEX "idx_notifications_recipient_id"`);
    await queryRunner.query(`DROP TABLE "notifications"`);
    await queryRunner.query(`DROP TYPE "notification_type_enum"`);

    await queryRunner.query(`DROP INDEX "idx_bookmarks_post_id"`);
    await queryRunner.query(`DROP INDEX "idx_bookmarks_user_id"`);
    await queryRunner.query(`DROP TABLE "bookmarks"`);

    await queryRunner.query(`DROP INDEX "idx_follows_following_id"`);
    await queryRunner.query(`DROP INDEX "idx_follows_follower_id"`);
    await queryRunner.query(`DROP TABLE "follows"`);
    await queryRunner.query(`DROP TYPE "follow_status_enum"`);

    await queryRunner.query(`DROP INDEX "idx_comments_parent_id"`);
    await queryRunner.query(`DROP INDEX "idx_comments_post_id"`);
    await queryRunner.query(`DROP INDEX "idx_comments_user_id"`);
    await queryRunner.query(`DROP TABLE "comments"`);

    await queryRunner.query(`DROP INDEX "idx_likes_post_id"`);
    await queryRunner.query(`DROP INDEX "idx_likes_user_id"`);
    await queryRunner.query(`DROP TABLE "likes"`);

    await queryRunner.query(`DROP INDEX "idx_post_media_post_id"`);
    await queryRunner.query(`DROP INDEX "idx_post_media_owner_id"`);
    await queryRunner.query(`DROP TABLE "post_media"`);
    await queryRunner.query(`DROP TYPE "media_type_enum"`);

    await queryRunner.query(`DROP INDEX "idx_posts_cursor"`);
    await queryRunner.query(`DROP INDEX "idx_posts_user_id"`);
    await queryRunner.query(`DROP TABLE "posts"`);
    await queryRunner.query(`DROP TYPE "post_visibility_enum"`);

    await queryRunner.query(
      `ALTER TABLE "profiles" DROP COLUMN "is_private"`,
    );
  }
}
