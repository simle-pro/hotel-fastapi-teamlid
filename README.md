Система бронирования отелей 
Каждый работает в своей Git-ветке и меняет код только в папке своего сервиса.Участник Папка  services/user-service/  yahyo
services/hotel-service/   zainab
services/booking-service/   umed

Docker 
Каждый создаёт в своей папке Dockerfile, requirements.txt и .env.example. В Git добавляем только примеры настроек без паролей и
секретных ключей. Локальный .env оставляем у себя.
Общий docker-compose.yml в корне проекта настраивает один участник, который объединяет сервисы. Остальные этот файл не меняют.

проекта одной командой docker compose up --build. 

/
/
/
тз внутри докс