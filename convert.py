#!/usr/bin/env python3
"""Конвертація MovieLens 1M з Latin-1 .dat у CSV UTF-8 для LOAD CSV."""

from __future__ import annotations

import csv
import re
from pathlib import Path

# Корінь репозиторію: скрипт лежить поруч із каталогами ml-1m/ та import/.
ROOT = Path(__file__).resolve().parent
SOURCE_DIR = ROOT / "ml-1m"
IMPORT_DIR = ROOT / "import"

# Рік стоїть у хвості назви, наприклад "Toy Story (1995)".
YEAR_RE = re.compile(r"\((\d{4})\)\s*$")


def extract_year(title: str) -> str:
    """Повертає рік із хвоста назви або порожній рядок, якщо року немає."""
    match = YEAR_RE.search(title)
    return match.group(1) if match else ""


def convert_movies() -> None:
    """movies.dat: MovieID::Title::Genres → movieId,title,year,genres."""
    source = SOURCE_DIR / "movies.dat"
    target = IMPORT_DIR / "movies.csv"
    with source.open(encoding="latin-1") as f_in, target.open(
        "w", newline="", encoding="utf-8"
    ) as f_out:
        writer = csv.writer(f_out)
        writer.writerow(["movieId", "title", "year", "genres"])
        for line in f_in:
            movie_id, title, genres = line.strip().split("::")
            writer.writerow([movie_id, title, extract_year(title), genres])


def convert_users() -> None:
    """users.dat: UserID::Gender::Age::Occupation::Zip → без zip-коду."""
    source = SOURCE_DIR / "users.dat"
    target = IMPORT_DIR / "users.csv"
    with source.open(encoding="latin-1") as f_in, target.open(
        "w", newline="", encoding="utf-8"
    ) as f_out:
        writer = csv.writer(f_out)
        writer.writerow(["userId", "gender", "age", "occupation"])
        for line in f_in:
            parts = line.strip().split("::")
            # Zip не потрібен для графа, тож лишаємо лише перші чотири поля.
            writer.writerow(parts[:4])


def convert_ratings() -> None:
    """ratings.dat: UserID::MovieID::Rating::Timestamp."""
    source = SOURCE_DIR / "ratings.dat"
    target = IMPORT_DIR / "ratings.csv"
    with source.open(encoding="latin-1") as f_in, target.open(
        "w", newline="", encoding="utf-8"
    ) as f_out:
        writer = csv.writer(f_out)
        writer.writerow(["userId", "movieId", "rating", "timestamp"])
        for line in f_in:
            writer.writerow(line.strip().split("::"))


def main() -> None:
    IMPORT_DIR.mkdir(exist_ok=True)
    convert_movies()
    convert_users()
    convert_ratings()
    print("Готово: import/movies.csv, import/users.csv, import/ratings.csv")


if __name__ == "__main__":
    main()
