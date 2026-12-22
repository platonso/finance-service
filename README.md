# Контейнеризация Finance Manager

Репозиторий: <https://github.com/platonso/finance-service>

## Выбранный проект

**Finance Manager** - консольное Java-приложение для учёта личных доходов и расходов. Оно поддерживает пользователей, категории, бюджеты, статистику, переводы и импорт/экспорт CSV. Проект собирается Maven с Java 21 и создаёт исполняемый JAR `finance-manager-1.0.0.jar`.

В рамках задания приложение упаковано в Docker-образ. Для хранения образов используется **GitHub Container Registry (GHCR)**.

## Dockerfile и многоэтапная сборка

Файл [Dockerfile](Dockerfile) реализует многоэтапную сборку:

1. Этап `build` использует Maven с Java 21, копирует исходный код и собирает исполняемый JAR.
2. Этап `runtime` использует только Java Runtime Environment. В него копируется готовый JAR; исходный код, Maven и зависимости сборки в финальный образ не попадают.

```dockerfile
FROM maven:3.9.9-eclipse-temurin-21 AS build
WORKDIR /build

COPY pom.xml ./
COPY src ./src
RUN mvn --batch-mode package -DskipTests

FROM eclipse-temurin:21-jre AS runtime
WORKDIR /app

COPY --from=build /build/target/finance-manager-1.0.0.jar app.jar

ENTRYPOINT ["java", "-jar", "/app/app.jar"]
```

Команда `ENTRYPOINT` запускает консольное приложение. Рабочие данные создаются в каталоге `data/` внутри контейнера. Чтобы сохранять их между перезапусками, укажите Docker volume:

```bash
docker run --rm -it -v finance-data:/app/data finance-manager:local
```

## Локальная сборка и запуск

```bash
docker build -t finance-manager:local .
docker run --rm -it finance-manager:local
```

После запуска появится приглашение `Finance service. Введите help для справки.`. Для проверки можно ввести:

```text
help
exit
```

Локальная проверка выполнена: образ успешно собран, контейнер запускает приложение и корректно выводит справку по командам.

## GitHub Actions

Конфигурация находится в [.github/workflows/ci-cd.yml](.github/workflows/ci-cd.yml). Workflow запускается при каждом `push` и `pull_request`.

```yaml
name: Build, test and package

on: [push, pull_request]

permissions:
  contents: read
  packages: write

jobs:
  build-and-test:
    name: Build and test Java application
    runs-on: ubuntu-latest
    steps:
      - name: Check out source code
        uses: actions/checkout@v4
      - name: Set up Java 21 and Maven cache
        uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: '21'
          cache: maven
      - name: Build, test and check formatting
        run: mvn --batch-mode verify
      - name: Upload executable JAR
        uses: actions/upload-artifact@v4
        with:
          name: finance-manager-jar
          path: target/finance-manager-1.0.0.jar
          if-no-files-found: error
          retention-days: 14

  publish-image:
    name: Build and publish Docker image
    needs: build-and-test
    if: github.event_name == 'push'
    runs-on: ubuntu-latest
    steps:
      - name: Check out source code
        uses: actions/checkout@v4
      - name: Log in to GitHub Container Registry
        uses: docker/login-action@v3
        with:
          registry: ghcr.io
          username: ${{ github.actor }}
          password: ${{ secrets.GITHUB_TOKEN }}
      - name: Create image tags and labels
        id: metadata
        uses: docker/metadata-action@v5
        with:
          images: ghcr.io/${{ github.repository_owner }}/finance-service
          tags: |
            type=sha,prefix=sha-
            type=ref,event=branch
            type=raw,value=latest,enable={{is_default_branch}}
      - name: Build and publish image
        uses: docker/build-push-action@v6
        with:
          context: .
          push: true
          tags: ${{ steps.metadata.outputs.tags }}
          labels: ${{ steps.metadata.outputs.labels }}
```

### Описание job

| Job | Назначение |
| --- | --- |
| `build-and-test` | Получает исходный код (`actions/checkout`), устанавливает Java 21 и кэш Maven (`actions/setup-java`), запускает `mvn --batch-mode verify` и прикрепляет JAR как artifact (`actions/upload-artifact`). Запускается на `push` и `pull_request`. |
| `publish-image` | Запускается только на `push` после успешной `build-and-test`. Авторизуется в GHCR через встроенный `GITHUB_TOKEN`, формирует теги (`docker/metadata-action`) и собирает с публикацией образ (`docker/build-push-action`). |

В конфигурации не используются личные токены или пароли: GitHub автоматически передаёт ограниченный `GITHUB_TOKEN` внутри runner. Разрешение `packages: write` необходимо для публикации образа в GHCR.

## Теги и публикация образа

Образ публикуется по адресу:

```text
ghcr.io/platonso/finance-service
```

Workflow назначает теги:

- `sha-<полный-хеш-коммита>` - точная версия образа для конкретного коммита;
- `<имя-ветки>` - актуальная версия ветки, например `homework-2-docker`;
- `latest` - версия default-ветки (`main`).

После успешной job опубликованный образ можно скачать и запустить:

```bash
docker pull ghcr.io/platonso/finance-service:homework-2-docker
docker run --rm -it ghcr.io/platonso/finance-service:homework-2-docker
```

После попадания изменений в `main` можно использовать:

```bash
docker pull ghcr.io/platonso/finance-service:latest
docker run --rm -it ghcr.io/platonso/finance-service:latest
```

Если package в GHCR имеет приватную видимость, перед скачиванием выполните `docker login ghcr.io` с GitHub personal access token, которому выдано право `read:packages`. Для публичного package авторизация не требуется.

## Возможные сложности

- При первой локальной сборке Docker скачивает базовые образы Maven и JRE, поэтому она занимает больше времени.
- GitHub Actions публикует образ только при `push`, а для `pull_request` выполняет только безопасные проверки сборки и тестов.
- Тег `latest` намеренно формируется только для default-ветки, чтобы черновые ветки не заменяли стабильный образ.
