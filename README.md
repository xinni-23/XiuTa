# XiuTa

Open this folder in Android Studio. Replace the key placeholder in lib/main.dart with your Supabase publishable or anon key. Run flutter pub get, then flutter run.

The database, storage policies, RPCs and two Edge Functions (sign-in-with-id and invite-account) must already exist in your Supabase project. If not, use the separate backend setup archive to configure them. Do not put a secret key in the mobile app. The backend setup is not needed inside the Flutter folder.

This is a structural cleanup of the previous revision, not a full rewrite. Flutter runtime tests have not been performed.

To enable report feedback, apply [the feedback migration](supabase/migrations/20261213000100_report_feedback.sql) to the Supabase project after the base schema. The migration allows one submission per completed report from its signed-in owner and read access for active administrators.
