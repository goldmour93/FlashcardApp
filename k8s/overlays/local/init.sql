\getenv app_password APP_PASSWORD
CREATE ROLE flashcard_api LOGIN PASSWORD :'app_password';
GRANT CONNECT ON DATABASE flashcards TO flashcard_api;
GRANT USAGE, CREATE ON SCHEMA public TO flashcard_api;
