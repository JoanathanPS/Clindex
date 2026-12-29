-- Baseline: the live Clindex schema on 2026-12-29, before keepalive_ping.
-- Recorded as applied on the live project. Do not run it there.


SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

COMMENT ON SCHEMA "public" IS 'standard public schema';

CREATE EXTENSION IF NOT EXISTS "pg_stat_statements" WITH SCHEMA "extensions";

CREATE EXTENSION IF NOT EXISTS "pgcrypto" WITH SCHEMA "extensions";

CREATE EXTENSION IF NOT EXISTS "supabase_vault" WITH SCHEMA "vault";

CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA "extensions";

CREATE TYPE "public"."drug_verdict" AS ENUM (
    'safe',
    'caution',
    'avoid'
);

ALTER TYPE "public"."drug_verdict" OWNER TO "postgres";

CREATE TYPE "public"."engine_type" AS ENUM (
    'ai',
    'manual'
);

ALTER TYPE "public"."engine_type" OWNER TO "postgres";

CREATE TYPE "public"."prescription_status" AS ENUM (
    'draft',
    'interviewing',
    'completed',
    'cancelled'
);

ALTER TYPE "public"."prescription_status" OWNER TO "postgres";

CREATE TYPE "public"."severity_level" AS ENUM (
    'critical',
    'high',
    'moderate',
    'low',
    'safe'
);

ALTER TYPE "public"."severity_level" OWNER TO "postgres";

CREATE TYPE "public"."user_role" AS ENUM (
    'clinician',
    'pharmacist',
    'researcher',
    'admin'
);

ALTER TYPE "public"."user_role" OWNER TO "postgres";

CREATE OR REPLACE FUNCTION "public"."current_user_role"() RETURNS "public"."user_role"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
    select role from public.profiles where id = auth.uid();
$$;

ALTER FUNCTION "public"."current_user_role"() OWNER TO "postgres";

CREATE OR REPLACE FUNCTION "public"."handle_new_user"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
    insert into public.profiles (id, email, display_name)
    values (
        new.id,
        new.email,
        coalesce(new.raw_user_meta_data ->> 'display_name', split_part(new.email, '@', 1))
    );
    return new;
end;
$$;

ALTER FUNCTION "public"."handle_new_user"() OWNER TO "postgres";

CREATE OR REPLACE FUNCTION "public"."rls_auto_enable"() RETURNS "event_trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'pg_catalog'
    AS $$
DECLARE
  cmd record;
BEGIN
  FOR cmd IN
    SELECT *
    FROM pg_event_trigger_ddl_commands()
    WHERE command_tag IN ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
      AND object_type IN ('table','partitioned table')
  LOOP
     IF cmd.schema_name IS NOT NULL AND cmd.schema_name IN ('public') AND cmd.schema_name NOT IN ('pg_catalog','information_schema') AND cmd.schema_name NOT LIKE 'pg_toast%' AND cmd.schema_name NOT LIKE 'pg_temp%' THEN
      BEGIN
        EXECUTE format('alter table if exists %s enable row level security', cmd.object_identity);
        RAISE LOG 'rls_auto_enable: enabled RLS on %', cmd.object_identity;
      EXCEPTION
        WHEN OTHERS THEN
          RAISE LOG 'rls_auto_enable: failed to enable RLS on %', cmd.object_identity;
      END;
     ELSE
        RAISE LOG 'rls_auto_enable: skip % (either system schema or not in enforced list: %.)', cmd.object_identity, cmd.schema_name;
     END IF;
  END LOOP;
END;
$$;

ALTER FUNCTION "public"."rls_auto_enable"() OWNER TO "postgres";

SET default_tablespace = '';

SET default_table_access_method = "heap";

CREATE TABLE IF NOT EXISTS "public"."audit_log" (
    "id" bigint NOT NULL,
    "actor_id" "uuid",
    "action" "text" NOT NULL,
    "entity_type" "text" NOT NULL,
    "entity_id" "text",
    "before" "jsonb",
    "after" "jsonb",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);

ALTER TABLE "public"."audit_log" OWNER TO "postgres";

CREATE SEQUENCE IF NOT EXISTS "public"."audit_log_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE "public"."audit_log_id_seq" OWNER TO "postgres";

ALTER SEQUENCE "public"."audit_log_id_seq" OWNED BY "public"."audit_log"."id";

CREATE TABLE IF NOT EXISTS "public"."benchmark_cases" (
    "id" integer NOT NULL,
    "description" "text" NOT NULL,
    "drug_list" "jsonb" NOT NULL,
    "expected_results" "jsonb" NOT NULL,
    "patient_profile" "jsonb"
);

ALTER TABLE "public"."benchmark_cases" OWNER TO "postgres";

CREATE SEQUENCE IF NOT EXISTS "public"."benchmark_cases_id_seq"
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE "public"."benchmark_cases_id_seq" OWNER TO "postgres";

ALTER SEQUENCE "public"."benchmark_cases_id_seq" OWNED BY "public"."benchmark_cases"."id";

CREATE TABLE IF NOT EXISTS "public"."drug_assessments" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "prescription_id" "uuid" NOT NULL,
    "drug_name" "text" NOT NULL,
    "verdict" "public"."drug_verdict" NOT NULL,
    "driving_factor" "text",
    "side_effects" "text",
    "source_citation" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);

ALTER TABLE "public"."drug_assessments" OWNER TO "postgres";

CREATE TABLE IF NOT EXISTS "public"."drug_mapping" (
    "id" integer NOT NULL,
    "drug_name" "text" NOT NULL,
    "rxcui" "text",
    "drug_class" "text",
    "mechanism_flag" integer DEFAULT 0 NOT NULL,
    "risk_factor_flag" integer DEFAULT 0 NOT NULL
);

ALTER TABLE "public"."drug_mapping" OWNER TO "postgres";

CREATE SEQUENCE IF NOT EXISTS "public"."drug_mapping_id_seq"
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE "public"."drug_mapping_id_seq" OWNER TO "postgres";

ALTER SEQUENCE "public"."drug_mapping_id_seq" OWNED BY "public"."drug_mapping"."id";

CREATE TABLE IF NOT EXISTS "public"."drug_patient_risk_rules" (
    "id" integer NOT NULL,
    "drug_name" "text" NOT NULL,
    "trigger_type" "text" NOT NULL,
    "trigger_condition" "text" NOT NULL,
    "risk_level" "public"."drug_verdict" NOT NULL,
    "effect" "text",
    "recommended_action" "text"
);

ALTER TABLE "public"."drug_patient_risk_rules" OWNER TO "postgres";

CREATE SEQUENCE IF NOT EXISTS "public"."drug_patient_risk_rules_id_seq"
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE "public"."drug_patient_risk_rules_id_seq" OWNER TO "postgres";

ALTER SEQUENCE "public"."drug_patient_risk_rules_id_seq" OWNED BY "public"."drug_patient_risk_rules"."id";

CREATE TABLE IF NOT EXISTS "public"."evaluation_runs" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "engine" "public"."engine_type" NOT NULL,
    "accuracy" numeric(6,4),
    "precision" numeric(6,4),
    "recall" numeric(6,4),
    "f1" numeric(6,4),
    "fpr" numeric(6,4),
    "fnr" numeric(6,4),
    "avg_time_ms" numeric(10,2),
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);

ALTER TABLE "public"."evaluation_runs" OWNER TO "postgres";

CREATE TABLE IF NOT EXISTS "public"."interaction_results" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "prescription_id" "uuid" NOT NULL,
    "drug_a" "text" NOT NULL,
    "drug_b" "text" NOT NULL,
    "severity" "public"."severity_level" NOT NULL,
    "mechanism" "text",
    "explanation" "text",
    "engine" "public"."engine_type" DEFAULT 'ai'::"public"."engine_type" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);

ALTER TABLE "public"."interaction_results" OWNER TO "postgres";

CREATE TABLE IF NOT EXISTS "public"."interactions_seed" (
    "id" integer NOT NULL,
    "drug_a" "text" NOT NULL,
    "drug_b" "text" NOT NULL,
    "severity" "public"."severity_level" NOT NULL,
    "mechanism" "text",
    "action" "text"
);

ALTER TABLE "public"."interactions_seed" OWNER TO "postgres";

CREATE SEQUENCE IF NOT EXISTS "public"."interactions_seed_id_seq"
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE "public"."interactions_seed_id_seq" OWNER TO "postgres";

ALTER SEQUENCE "public"."interactions_seed_id_seq" OWNED BY "public"."interactions_seed"."id";

CREATE TABLE IF NOT EXISTS "public"."interview_responses" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "session_id" "uuid" NOT NULL,
    "field_name" "text" NOT NULL,
    "question_text" "text" NOT NULL,
    "answer" "jsonb" NOT NULL,
    "answered_at" timestamp with time zone DEFAULT "now"() NOT NULL
);

ALTER TABLE "public"."interview_responses" OWNER TO "postgres";

CREATE TABLE IF NOT EXISTS "public"."interview_sessions" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "prescription_id" "uuid" NOT NULL,
    "status" "text" DEFAULT 'in_progress'::"text" NOT NULL,
    "started_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "completed_at" timestamp with time zone
);

ALTER TABLE "public"."interview_sessions" OWNER TO "postgres";

CREATE TABLE IF NOT EXISTS "public"."keepalive" (
    "id" integer NOT NULL
);

ALTER TABLE "public"."keepalive" OWNER TO "postgres";

CREATE TABLE IF NOT EXISTS "public"."patients" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "created_by" "uuid" NOT NULL,
    "name" "text" NOT NULL,
    "age" integer,
    "gender" "text",
    "weight_kg" numeric(5,2),
    "height_cm" numeric(5,2),
    "pregnant" boolean,
    "breastfeeding" boolean,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);

ALTER TABLE "public"."patients" OWNER TO "postgres";

CREATE TABLE IF NOT EXISTS "public"."prescription_items" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "prescription_id" "uuid" NOT NULL,
    "drug_name" "text" NOT NULL,
    "rxcui" "text",
    "dosage" "text",
    "route" "text"
);

ALTER TABLE "public"."prescription_items" OWNER TO "postgres";

CREATE TABLE IF NOT EXISTS "public"."prescriptions" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "patient_id" "uuid" NOT NULL,
    "clinician_id" "uuid" NOT NULL,
    "status" "public"."prescription_status" DEFAULT 'draft'::"public"."prescription_status" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "assessment_summary" "text"
);

ALTER TABLE "public"."prescriptions" OWNER TO "postgres";

CREATE TABLE IF NOT EXISTS "public"."profiles" (
    "id" "uuid" NOT NULL,
    "email" "text" NOT NULL,
    "role" "public"."user_role" DEFAULT 'clinician'::"public"."user_role" NOT NULL,
    "display_name" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);

ALTER TABLE "public"."profiles" OWNER TO "postgres";

ALTER TABLE ONLY "public"."audit_log" ALTER COLUMN "id" SET DEFAULT "nextval"('"public"."audit_log_id_seq"'::"regclass");

ALTER TABLE ONLY "public"."benchmark_cases" ALTER COLUMN "id" SET DEFAULT "nextval"('"public"."benchmark_cases_id_seq"'::"regclass");

ALTER TABLE ONLY "public"."drug_mapping" ALTER COLUMN "id" SET DEFAULT "nextval"('"public"."drug_mapping_id_seq"'::"regclass");

ALTER TABLE ONLY "public"."drug_patient_risk_rules" ALTER COLUMN "id" SET DEFAULT "nextval"('"public"."drug_patient_risk_rules_id_seq"'::"regclass");

ALTER TABLE ONLY "public"."interactions_seed" ALTER COLUMN "id" SET DEFAULT "nextval"('"public"."interactions_seed_id_seq"'::"regclass");

ALTER TABLE ONLY "public"."audit_log"
    ADD CONSTRAINT "audit_log_pkey" PRIMARY KEY ("id");

ALTER TABLE ONLY "public"."benchmark_cases"
    ADD CONSTRAINT "benchmark_cases_pkey" PRIMARY KEY ("id");

ALTER TABLE ONLY "public"."drug_assessments"
    ADD CONSTRAINT "drug_assessments_pkey" PRIMARY KEY ("id");

ALTER TABLE ONLY "public"."drug_mapping"
    ADD CONSTRAINT "drug_mapping_drug_name_key" UNIQUE ("drug_name");

ALTER TABLE ONLY "public"."drug_mapping"
    ADD CONSTRAINT "drug_mapping_pkey" PRIMARY KEY ("id");

ALTER TABLE ONLY "public"."drug_patient_risk_rules"
    ADD CONSTRAINT "drug_patient_risk_rules_pkey" PRIMARY KEY ("id");

ALTER TABLE ONLY "public"."evaluation_runs"
    ADD CONSTRAINT "evaluation_runs_pkey" PRIMARY KEY ("id");

ALTER TABLE ONLY "public"."interaction_results"
    ADD CONSTRAINT "interaction_results_pkey" PRIMARY KEY ("id");

ALTER TABLE ONLY "public"."interactions_seed"
    ADD CONSTRAINT "interactions_seed_drug_a_drug_b_key" UNIQUE ("drug_a", "drug_b");

ALTER TABLE ONLY "public"."interactions_seed"
    ADD CONSTRAINT "interactions_seed_pkey" PRIMARY KEY ("id");

ALTER TABLE ONLY "public"."interview_responses"
    ADD CONSTRAINT "interview_responses_pkey" PRIMARY KEY ("id");

ALTER TABLE ONLY "public"."interview_sessions"
    ADD CONSTRAINT "interview_sessions_pkey" PRIMARY KEY ("id");

ALTER TABLE ONLY "public"."keepalive"
    ADD CONSTRAINT "keepalive_pkey" PRIMARY KEY ("id");

ALTER TABLE ONLY "public"."patients"
    ADD CONSTRAINT "patients_pkey" PRIMARY KEY ("id");

ALTER TABLE ONLY "public"."prescription_items"
    ADD CONSTRAINT "prescription_items_pkey" PRIMARY KEY ("id");

ALTER TABLE ONLY "public"."prescriptions"
    ADD CONSTRAINT "prescriptions_pkey" PRIMARY KEY ("id");

ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_email_key" UNIQUE ("email");

ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_pkey" PRIMARY KEY ("id");

ALTER TABLE ONLY "public"."audit_log"
    ADD CONSTRAINT "audit_log_actor_id_fkey" FOREIGN KEY ("actor_id") REFERENCES "public"."profiles"("id");

ALTER TABLE ONLY "public"."drug_assessments"
    ADD CONSTRAINT "drug_assessments_prescription_id_fkey" FOREIGN KEY ("prescription_id") REFERENCES "public"."prescriptions"("id") ON DELETE CASCADE;

ALTER TABLE ONLY "public"."interaction_results"
    ADD CONSTRAINT "interaction_results_prescription_id_fkey" FOREIGN KEY ("prescription_id") REFERENCES "public"."prescriptions"("id") ON DELETE CASCADE;

ALTER TABLE ONLY "public"."interview_responses"
    ADD CONSTRAINT "interview_responses_session_id_fkey" FOREIGN KEY ("session_id") REFERENCES "public"."interview_sessions"("id") ON DELETE CASCADE;

ALTER TABLE ONLY "public"."interview_sessions"
    ADD CONSTRAINT "interview_sessions_prescription_id_fkey" FOREIGN KEY ("prescription_id") REFERENCES "public"."prescriptions"("id") ON DELETE CASCADE;

ALTER TABLE ONLY "public"."patients"
    ADD CONSTRAINT "patients_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "public"."profiles"("id");

ALTER TABLE ONLY "public"."prescription_items"
    ADD CONSTRAINT "prescription_items_prescription_id_fkey" FOREIGN KEY ("prescription_id") REFERENCES "public"."prescriptions"("id") ON DELETE CASCADE;

ALTER TABLE ONLY "public"."prescriptions"
    ADD CONSTRAINT "prescriptions_clinician_id_fkey" FOREIGN KEY ("clinician_id") REFERENCES "public"."profiles"("id");

ALTER TABLE ONLY "public"."prescriptions"
    ADD CONSTRAINT "prescriptions_patient_id_fkey" FOREIGN KEY ("patient_id") REFERENCES "public"."patients"("id") ON DELETE CASCADE;

ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_id_fkey" FOREIGN KEY ("id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;

CREATE POLICY "assessments_admin_all" ON "public"."drug_assessments" USING (("public"."current_user_role"() = 'admin'::"public"."user_role"));

CREATE POLICY "assessments_owner_read" ON "public"."drug_assessments" FOR SELECT USING ((EXISTS ( SELECT 1
   FROM "public"."prescriptions"
  WHERE (("prescriptions"."id" = "drug_assessments"."prescription_id") AND ("prescriptions"."clinician_id" = "auth"."uid"())))));

CREATE POLICY "audit_insert" ON "public"."audit_log" FOR INSERT WITH CHECK (("auth"."role"() = 'authenticated'::"text"));

ALTER TABLE "public"."audit_log" ENABLE ROW LEVEL SECURITY;

CREATE POLICY "audit_select" ON "public"."audit_log" FOR SELECT USING (("public"."current_user_role"() = ANY (ARRAY['researcher'::"public"."user_role", 'admin'::"public"."user_role"])));

CREATE POLICY "benchmark_admin_all" ON "public"."benchmark_cases" USING (("public"."current_user_role"() = 'admin'::"public"."user_role"));

ALTER TABLE "public"."benchmark_cases" ENABLE ROW LEVEL SECURITY;

CREATE POLICY "benchmark_read" ON "public"."benchmark_cases" FOR SELECT USING (("public"."current_user_role"() = ANY (ARRAY['researcher'::"public"."user_role", 'admin'::"public"."user_role"])));

ALTER TABLE "public"."drug_assessments" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."drug_mapping" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."drug_patient_risk_rules" ENABLE ROW LEVEL SECURITY;

CREATE POLICY "eval_admin_insert" ON "public"."evaluation_runs" FOR INSERT WITH CHECK (("public"."current_user_role"() = 'admin'::"public"."user_role"));

CREATE POLICY "eval_read" ON "public"."evaluation_runs" FOR SELECT USING (("public"."current_user_role"() = ANY (ARRAY['researcher'::"public"."user_role", 'admin'::"public"."user_role"])));

ALTER TABLE "public"."evaluation_runs" ENABLE ROW LEVEL SECURITY;

CREATE POLICY "grounding_read" ON "public"."drug_mapping" FOR SELECT USING (("auth"."role"() = 'authenticated'::"text"));

CREATE POLICY "grounding_read" ON "public"."drug_patient_risk_rules" FOR SELECT USING (("auth"."role"() = 'authenticated'::"text"));

CREATE POLICY "grounding_read" ON "public"."interactions_seed" FOR SELECT USING (("auth"."role"() = 'authenticated'::"text"));

ALTER TABLE "public"."interaction_results" ENABLE ROW LEVEL SECURITY;

CREATE POLICY "interactions_admin_all" ON "public"."interaction_results" USING (("public"."current_user_role"() = 'admin'::"public"."user_role"));

CREATE POLICY "interactions_owner_read" ON "public"."interaction_results" FOR SELECT USING ((EXISTS ( SELECT 1
   FROM "public"."prescriptions"
  WHERE (("prescriptions"."id" = "interaction_results"."prescription_id") AND ("prescriptions"."clinician_id" = "auth"."uid"())))));

ALTER TABLE "public"."interactions_seed" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."interview_responses" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."interview_sessions" ENABLE ROW LEVEL SECURITY;

CREATE POLICY "items_admin_all" ON "public"."prescription_items" USING (("public"."current_user_role"() = 'admin'::"public"."user_role"));

CREATE POLICY "items_owner_all" ON "public"."prescription_items" USING ((EXISTS ( SELECT 1
   FROM "public"."prescriptions"
  WHERE (("prescriptions"."id" = "prescription_items"."prescription_id") AND ("prescriptions"."clinician_id" = "auth"."uid"())))));

ALTER TABLE "public"."keepalive" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."patients" ENABLE ROW LEVEL SECURITY;

CREATE POLICY "patients_admin_all" ON "public"."patients" USING (("public"."current_user_role"() = 'admin'::"public"."user_role"));

CREATE POLICY "patients_owner_all" ON "public"."patients" USING (("created_by" = "auth"."uid"()));

ALTER TABLE "public"."prescription_items" ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."prescriptions" ENABLE ROW LEVEL SECURITY;

CREATE POLICY "prescriptions_admin_all" ON "public"."prescriptions" USING (("public"."current_user_role"() = 'admin'::"public"."user_role"));

CREATE POLICY "prescriptions_owner_all" ON "public"."prescriptions" USING (("clinician_id" = "auth"."uid"()));

ALTER TABLE "public"."profiles" ENABLE ROW LEVEL SECURITY;

CREATE POLICY "profiles_select_admin" ON "public"."profiles" FOR SELECT USING (("public"."current_user_role"() = 'admin'::"public"."user_role"));

CREATE POLICY "profiles_select_own" ON "public"."profiles" FOR SELECT USING (("id" = "auth"."uid"()));

CREATE POLICY "profiles_update_own" ON "public"."profiles" FOR UPDATE USING (("id" = "auth"."uid"())) WITH CHECK ((("id" = "auth"."uid"()) AND ("role" = ( SELECT "profiles_1"."role"
   FROM "public"."profiles" "profiles_1"
  WHERE ("profiles_1"."id" = "auth"."uid"())))));

CREATE POLICY "read keepalive" ON "public"."keepalive" FOR SELECT USING (true);

CREATE POLICY "responses_admin_all" ON "public"."interview_responses" USING (("public"."current_user_role"() = 'admin'::"public"."user_role"));

CREATE POLICY "responses_owner_all" ON "public"."interview_responses" USING ((EXISTS ( SELECT 1
   FROM ("public"."interview_sessions" "s"
     JOIN "public"."prescriptions" "p" ON (("p"."id" = "s"."prescription_id")))
  WHERE (("s"."id" = "interview_responses"."session_id") AND ("p"."clinician_id" = "auth"."uid"())))));

CREATE POLICY "sessions_admin_all" ON "public"."interview_sessions" USING (("public"."current_user_role"() = 'admin'::"public"."user_role"));

CREATE POLICY "sessions_owner_all" ON "public"."interview_sessions" USING ((EXISTS ( SELECT 1
   FROM "public"."prescriptions"
  WHERE (("prescriptions"."id" = "interview_sessions"."prescription_id") AND ("prescriptions"."clinician_id" = "auth"."uid"())))));

ALTER PUBLICATION "supabase_realtime" OWNER TO "postgres";

GRANT USAGE ON SCHEMA "public" TO "postgres";
GRANT USAGE ON SCHEMA "public" TO "anon";
GRANT USAGE ON SCHEMA "public" TO "authenticated";
GRANT USAGE ON SCHEMA "public" TO "service_role";

-- Clear Supabase's default grants, so only the live grants below remain
revoke all on all tables in schema public from anon, authenticated, service_role;
revoke all on all sequences in schema public from anon, authenticated, service_role;
do $baseline$
declare f regprocedure;
begin
  -- functions that belong to an extension are left alone
  for f in select p.oid from pg_proc p where p.pronamespace = 'public'::regnamespace
    and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')
  loop
    execute format('revoke all on routine %s from anon, authenticated, service_role', f);
  end loop;
end $baseline$;

REVOKE ALL ON FUNCTION "public"."current_user_role"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."current_user_role"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."current_user_role"() TO "service_role";

REVOKE ALL ON FUNCTION "public"."handle_new_user"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."handle_new_user"() TO "service_role";

REVOKE ALL ON FUNCTION "public"."rls_auto_enable"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."rls_auto_enable"() TO "service_role";

GRANT ALL ON TABLE "public"."audit_log" TO "anon";
GRANT ALL ON TABLE "public"."audit_log" TO "authenticated";
GRANT ALL ON TABLE "public"."audit_log" TO "service_role";

GRANT ALL ON SEQUENCE "public"."audit_log_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."audit_log_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."audit_log_id_seq" TO "service_role";

GRANT ALL ON TABLE "public"."benchmark_cases" TO "anon";
GRANT ALL ON TABLE "public"."benchmark_cases" TO "authenticated";
GRANT ALL ON TABLE "public"."benchmark_cases" TO "service_role";

GRANT ALL ON SEQUENCE "public"."benchmark_cases_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."benchmark_cases_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."benchmark_cases_id_seq" TO "service_role";

GRANT ALL ON TABLE "public"."drug_assessments" TO "anon";
GRANT ALL ON TABLE "public"."drug_assessments" TO "authenticated";
GRANT ALL ON TABLE "public"."drug_assessments" TO "service_role";

GRANT ALL ON TABLE "public"."drug_mapping" TO "anon";
GRANT ALL ON TABLE "public"."drug_mapping" TO "authenticated";
GRANT ALL ON TABLE "public"."drug_mapping" TO "service_role";

GRANT ALL ON SEQUENCE "public"."drug_mapping_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."drug_mapping_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."drug_mapping_id_seq" TO "service_role";

GRANT ALL ON TABLE "public"."drug_patient_risk_rules" TO "anon";
GRANT ALL ON TABLE "public"."drug_patient_risk_rules" TO "authenticated";
GRANT ALL ON TABLE "public"."drug_patient_risk_rules" TO "service_role";

GRANT ALL ON SEQUENCE "public"."drug_patient_risk_rules_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."drug_patient_risk_rules_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."drug_patient_risk_rules_id_seq" TO "service_role";

GRANT ALL ON TABLE "public"."evaluation_runs" TO "anon";
GRANT ALL ON TABLE "public"."evaluation_runs" TO "authenticated";
GRANT ALL ON TABLE "public"."evaluation_runs" TO "service_role";

GRANT ALL ON TABLE "public"."interaction_results" TO "anon";
GRANT ALL ON TABLE "public"."interaction_results" TO "authenticated";
GRANT ALL ON TABLE "public"."interaction_results" TO "service_role";

GRANT ALL ON TABLE "public"."interactions_seed" TO "anon";
GRANT ALL ON TABLE "public"."interactions_seed" TO "authenticated";
GRANT ALL ON TABLE "public"."interactions_seed" TO "service_role";

GRANT ALL ON SEQUENCE "public"."interactions_seed_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."interactions_seed_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."interactions_seed_id_seq" TO "service_role";

GRANT ALL ON TABLE "public"."interview_responses" TO "anon";
GRANT ALL ON TABLE "public"."interview_responses" TO "authenticated";
GRANT ALL ON TABLE "public"."interview_responses" TO "service_role";

GRANT ALL ON TABLE "public"."interview_sessions" TO "anon";
GRANT ALL ON TABLE "public"."interview_sessions" TO "authenticated";
GRANT ALL ON TABLE "public"."interview_sessions" TO "service_role";

GRANT ALL ON TABLE "public"."keepalive" TO "anon";
GRANT ALL ON TABLE "public"."keepalive" TO "authenticated";
GRANT ALL ON TABLE "public"."keepalive" TO "service_role";

GRANT ALL ON TABLE "public"."patients" TO "anon";
GRANT ALL ON TABLE "public"."patients" TO "authenticated";
GRANT ALL ON TABLE "public"."patients" TO "service_role";

GRANT ALL ON TABLE "public"."prescription_items" TO "anon";
GRANT ALL ON TABLE "public"."prescription_items" TO "authenticated";
GRANT ALL ON TABLE "public"."prescription_items" TO "service_role";

GRANT ALL ON TABLE "public"."prescriptions" TO "anon";
GRANT ALL ON TABLE "public"."prescriptions" TO "authenticated";
GRANT ALL ON TABLE "public"."prescriptions" TO "service_role";

GRANT ALL ON TABLE "public"."profiles" TO "anon";
GRANT ALL ON TABLE "public"."profiles" TO "authenticated";
GRANT ALL ON TABLE "public"."profiles" TO "service_role";

ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "service_role";

ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "service_role";

ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "service_role";


-- Turns RLS on for every new public table
create event trigger ensure_rls on ddl_command_end
  when tag in ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
  execute function public.rls_auto_enable();

-- On Supabase-managed tables
set search_path = public, extensions;
-- trigger on auth.users
CREATE TRIGGER on_auth_user_created AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION handle_new_user();

reset all;
