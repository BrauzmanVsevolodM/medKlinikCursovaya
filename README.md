# medKlinikCursovaya

Курсовой проект: информационная система «Медицинская организация города». Состоит из Android-приложения «Моя медицина», локального HTTPS-сервера и базы данных PostgreSQL.

## Возможности

- Пациент: запись на приём, свои записи, медицинская карта, назначения и результаты, история госпитализаций.
- Врач: расписание на день, оформление приёма, диагнозы и назначения, стационар.
- Регистратура: поиск и регистрация пациентов.
- Лаборатория: выполнение назначений и ввод результатов.
- Администратор: сведения об организации, роли и журнал аудита.

## Технологии

- Приложение: Java 17, Android 8.0+ (minSdk 26), MVVM (Fragment, ViewModel, LiveData, репозитории).
- Сервер: Java 17, JDBC, HTTPS.
- База данных: PostgreSQL 18, схема `project`, триггеры, процедуры, представления, Row Level Security.

## Структура

| Папка | Содержимое |
| --- | --- |
| `mobile-app/app` | Android-приложение и модульные тесты |
| `mobile-app/server` | сервер приложения и скрипт ночного обслуживания базы |
| `database` | SQL-скрипты базы данных |

| Скрипт | Назначение |
| --- | --- |
| `01_schema.sql` | таблицы, ограничения, функции, политики доступа |
| `02_integrity.sql` | дополнительные проверки целостности |
| `03_demo_data.sql` | вымышленные демонстрационные данные |
| `04_objects.sql` | функции, представления, процедуры, триггеры |
| `05_app_login.sql` | вход через служебную учётную запись сервера |
| `06_string_types.sql`, `07_string_limits.sql` | домены и длина строковых полей |
| `08_value_ranges.sql` | допустимые диапазоны значений |
| `09_events.sql` | уведомления об изменении записей |
| `queries.sql` | запросы к базе по темам |
| `rollback` | откат скриптов 06–08, порядок: 08, 07, 06 |

## Запуск

Нужны Android Studio, JDK 21 и PostgreSQL 18. Скрипты запуска рассчитаны на Windows.

Команды выполняются в папке `mobile-app`.

1. Скопировать `local.properties.example` в `local.properties`, указать путь к Android SDK, адрес компьютера с сервером и пароль демонстрационных учётных записей.
2. Запустить базу и сервер:

   ```powershell
   .\start-demo.ps1
   ```

3. Собрать приложение:

   ```powershell
   .\gradlew.bat :app:assembleDebug
   ```

APK появится в `mobile-app\app\build\outputs\apk\debug`.

Телефон подключается к серверу по Wi-Fi через порт 9443. Для этого `start-demo.ps1` запускается с параметром `-LanAddress`, а в папке `%LOCALAPPDATA%\MedKlinikCursovaya` должны лежать ключ сервера `clinic-tls.p12` и файл с паролем к нему `clinic-tls-password.txt`. Сертификат для имени `medklinik.lan` хранится в `mobile-app/app/src/main/res/raw/clinic_server.pem`; для своего сервера его нужно заменить вместе с ключом.

## База данных отдельно

Команды выполняются в корне репозитория.

```powershell
createdb -U postgres medklinik
psql -U postgres -d medklinik -c "CREATE SCHEMA project"
psql -U postgres -d medklinik -v ON_ERROR_STOP=1 -c "SET medklinik.demo_password = 'ваш_пароль'" -f database/01_schema.sql -f database/02_integrity.sql -f database/03_demo_data.sql -f database/04_objects.sql -f database/05_app_login.sql -f database/06_string_types.sql -f database/07_string_limits.sql -f database/08_value_ranges.sql -f database/09_events.sql
```

## Демонстрационные учётные записи

Пароль общий, задаётся при создании базы.

| Логин | Кабинет |
| --- | --- |
| `morozov_a`, `sokolova_n` | пациенты |
| `ivanova_a` | врач |
| `nikolaeva_v` | регистратура |
| `novikova_s` | лаборатория |
| `shirokov_m` | администратор |

## Тесты

В папке `mobile-app`:

```powershell
.\gradlew.bat :app:testDebugUnitTest
```

На Windows тесты запускаются, только если путь к проекту не содержит кириллицы.
