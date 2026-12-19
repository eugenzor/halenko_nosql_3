// Частина 3. Запити: фільтрація, рекомендації, найкоротший шлях.

// ---------------------------------------------------------------------------
// Запит 1. Трилери із середньою оцінкою строго вище 4.0.
// Старт з вузла Genre використовує обмеження унікальності name і не сканує всі фільми.
// ---------------------------------------------------------------------------
MATCH (g:Genre {name: 'Thriller'})<-[:HAS_GENRE]-(m:Movie)
MATCH (m)<-[r:RATED]-()
WITH m, avg(r.rating) AS avgRating
WHERE avgRating > 4.0
RETURN m.title AS title, avgRating
ORDER BY avgRating DESC, title;

// ---------------------------------------------------------------------------
// Запит 2. Користувачі, які поставили оцінку 5 більш ніж 50 фільмам.
// Поріг строгий: рівно 50 п'ятірок у результат не входять.
// ---------------------------------------------------------------------------
MATCH (u:User)-[r:RATED]->(:Movie)
WHERE r.rating = 5
WITH u, count(r) AS fiveStarCount
WHERE fiveStarCount > 50
RETURN u.userId AS userId, fiveStarCount
ORDER BY fiveStarCount DESC, userId;

// ---------------------------------------------------------------------------
// Запит 3. Фільми, які userId 1 і 2 обидва оцінили на 4 або вище.
// ---------------------------------------------------------------------------
MATCH (u1:User {userId: 1})-[r1:RATED]->(m:Movie)<-[r2:RATED]-(u2:User {userId: 2})
WHERE r1.rating >= 4 AND r2.rating >= 4
RETURN m.movieId AS movieId, m.title AS title, r1.rating AS ratingUser1, r2.rating AS ratingUser2
ORDER BY title;

// ---------------------------------------------------------------------------
// Запит 4. Для кожного жанру середня оцінка і кількість оцінок.
// Фільм із кількома жанрами віддає свої оцінки кожному з них.
// ---------------------------------------------------------------------------
MATCH (g:Genre)<-[:HAS_GENRE]-(m:Movie)<-[r:RATED]-()
RETURN g.name AS genre, avg(r.rating) AS avgRating, count(r) AS ratingCount
ORDER BY avgRating DESC, genre;

// ---------------------------------------------------------------------------
// Запит 5. Рекомендації для userId = 1.
// Схожими вважаємо користувачів, які високо оцінили ті самі фільми, що й ціль.
// Пропонуємо лише фільми, яких ціль ще не оцінювала, топ-20 за кількістю таких користувачів.
// ---------------------------------------------------------------------------
MATCH (target:User {userId: 1})-[r:RATED]->(:Movie)
WHERE r.rating >= 4
WITH target
MATCH (target)-[r1:RATED]->(liked:Movie)<-[r2:RATED]-(other:User)
WHERE r1.rating >= 4 AND r2.rating >= 4 AND other <> target
WITH target, other, count(liked) AS overlap
ORDER BY overlap DESC
LIMIT 100
MATCH (other)-[r3:RATED]->(rec:Movie)
WHERE r3.rating >= 4
  AND NOT EXISTS { MATCH (target)-[:RATED]->(rec) }
WITH rec, count(DISTINCT other) AS score
RETURN rec.movieId AS movieId, rec.title AS title, score
ORDER BY score DESC, title
LIMIT 20;

// ---------------------------------------------------------------------------
// Запит 6. Найкоротший шлях між користувачами 1 і 2 через спільні фільми.
// Напрямок RATED не важливий: крок іде від користувача до фільму або назад.
// Обмеження довжини береже від вибуху обходу через популярні фільми.
// ---------------------------------------------------------------------------
MATCH (u1:User {userId: 1}), (u2:User {userId: 2})
MATCH path = shortestPath((u1)-[:RATED*..6]-(u2))
RETURN path, length(path) AS pathLength;
