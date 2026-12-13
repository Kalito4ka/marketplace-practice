# Marketplace

Обработка заказов на маркетплейсе товаров ручной работы. Решение проверяет
состав и стоимость заказа, обрабатывает результат оплаты, завершение и отмену
с возвратом. В проект включена исправленная версия Java.

## Структура

```text
marketplace-practice-code/
|-- java/
|   |-- src/main/java/          Реализация и демонстрация Main
|   |-- src/test/java/          16 групп проверок Java
|   `-- pom.xml                Сборка Maven и исполняемый JAR
|-- python/
|   |-- marketplace.py         Процедурная реализация
|   `-- test_marketplace.py    10 методов unittest
|-- sql/
|   |-- schema.sql             Таблицы, ограничения, индексы и триггеры
|   |-- seed.sql               Начальные данные для трёх заказов
|   |-- queries.sql            Предметные и диагностические запросы
|   `-- test_database.sql      28 групп проверок PostgreSQL
|-- scripts/
|   |-- manage_database.py     Запуск, создание, запросы и выгрузка базы
|   `-- run_tests.py           Общий запуск проверок
|-- compose.yaml              PostgreSQL 16
|-- .gitignore
`-- README.md
```

Примеры Java находятся в `ExampleData.java`, Python-примеры создаются в тестах,
а примеры базы находятся в `sql/seed.sql`. Внешние JSON-файлы не используются.
Java и Python работают в памяти; PostgreSQL является отдельной реализацией
модели хранения. Приложения пока не подключены к базе и внешним сервисам.

## Требования

Python 3.13, JDK 11 или новее. Для SQL-проверок нужны Docker Desktop
с запущенным Linux engine либо установленный PostgreSQL 16.
Maven 3.9 нужен только для дополнительного способа сборки через `pom.xml`.
Python-пакеты и Java-библиотеки устанавливать не требуется.

Все команды ниже выполняются из корня проекта в PowerShell.

## Python

```powershell
python -B -X utf8 scripts/run_tests.py --only python
```

## Java

Укажите JDK через `JAVA_HOME`, добавьте `javac` в PATH или передайте `--jdk`:

```powershell
python -B -X utf8 scripts/run_tests.py --only java --jdk "$env:USERPROFILE\.jdks\ms-11.0.30"
```

Скрипт собирает Java во временном каталоге, запускает 16 групп проверок
и демонстрацию `Main`. Для контрольного заказа ожидается 555000 копеек.

При установленном Maven можно собрать исполняемый JAR:

```powershell
mvn -f java/pom.xml package
java -Dfile.encoding=UTF-8 -jar java/target/marketplace-1.0.0.jar
```

На фазе `test` Maven запускает `MarketplaceTest` отдельным Java-процессом
через AntRun. Проверки используют `AssertionError`, а не JUnit.
При первом запуске Maven загружает плагины сборки.

## PostgreSQL

```powershell
python -B -X utf8 scripts/manage_database.py start
python -B -X utf8 scripts/manage_database.py create
python -B -X utf8 scripts/manage_database.py show
python -B -X utf8 scripts/run_tests.py --only sql
```

Команда `create` предназначена для пустой базы. При повторном выполнении
существующие таблицы вызовут отказ, данные не перезаписываются.
SQL-тесты создают схему `marketplace_test` внутри транзакции и завершаются
`ROLLBACK`, сохраняя содержимое `public`.

Параметры подключения: `localhost:55436`, база `marketplace_practice`,
пользователь `practice`, пароль `practice_demo`. Проект Compose называется
`marketplace-product` и использует собственный том данных.

Для выгрузки и остановки:

```powershell
python -B -X utf8 scripts/manage_database.py dump
docker compose down
```

Выгрузка создаётся в `output/marketplace_dump.sql`. Остановка сохраняет том базы.

Без Docker выполните в подготовленной базе через `psql`:

```powershell
psql -U postgres -d marketplace_practice -v ON_ERROR_STOP=1 -1 -f sql/schema.sql -f sql/seed.sql
psql -U postgres -d marketplace_practice -v ON_ERROR_STOP=1 -f sql/queries.sql
psql -U postgres -d marketplace_practice -v ON_ERROR_STOP=1 -f sql/test_database.sql
```

## Все проверки

После запуска PostgreSQL:

```powershell
python -B -X utf8 scripts/run_tests.py --jdk "$env:USERPROFILE\.jdks\ms-11.0.30"
```

Если JDK уже доступен через `JAVA_HOME` или PATH, параметр `--jdk` не нужен.
При ошибке выбранной проверки скрипт завершается с ненулевым кодом.
