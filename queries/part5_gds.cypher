// Частина 5. Алгоритми Graph Data Science.
// Результати стосуються зрізу з 50 000 найважчих ребер, а не повного графа оцінок.

// ===========================================================================
// 5.1 PageRank на графі фільмів
// ===========================================================================

// Матеріалізуємо неорієнтовані ребра між фільмами, які спільно високо оцінили користувачі.
// Пари впорядковані, лишаються фільми з більш ніж 20 оцінками і 50 000 найважчих ребер.
MATCH (m1:Movie)<-[r1:RATED]-(u:User)-[r2:RATED]->(m2:Movie)
WHERE r1.rating >= 4 AND r2.rating >= 4 AND id(m1) < id(m2)
WITH m1, m2, count(u) AS weight
WHERE COUNT { (m1)<-[:RATED]-() } > 20
  AND COUNT { (m2)<-[:RATED]-() } > 20
WITH m1, m2, weight
ORDER BY weight DESC
LIMIT 50000
MERGE (m1)-[co:CO_RATED]-(m2)
SET co.weight = weight;

MATCH ()-[co:CO_RATED]-()
RETURN count(co) / 2 AS coRatedEdges;

// Проєкція в пам'яті GDS: алгоритм не працює безпосередньо зі збереженим графом.
CALL gds.graph.project(
  'movieGraph',
  'Movie',
  { CO_RATED: { orientation: 'UNDIRECTED', properties: 'weight' } }
)
YIELD graphName, nodeCount, relationshipCount;

// PageRank з вагою спільної високої оцінки.
CALL gds.pageRank.stream('movieGraph', { relationshipWeightProperty: 'weight' })
YIELD nodeId, score
RETURN gds.util.asNode(nodeId).movieId AS movieId,
       gds.util.asNode(nodeId).title AS title,
       score
ORDER BY score DESC, title
LIMIT 20;

// Прибираємо проєкцію і тимчасові ребра, щоб не змішувати їх із базовою схемою.
CALL gds.graph.drop('movieGraph');
MATCH ()-[co:CO_RATED]-() DELETE co;

// ===========================================================================
// 5.2 Louvain на графі схожості користувачів
// ===========================================================================

// Користувачі пов'язані, якщо обидва високо оцінили спільні фільми.
// Знову лишаємо 50 000 найважчих ребер.
MATCH (u1:User)-[r1:RATED]->(m:Movie)<-[r2:RATED]-(u2:User)
WHERE r1.rating >= 4 AND r2.rating >= 4 AND id(u1) < id(u2)
WITH u1, u2, count(m) AS weight
WITH u1, u2, weight
ORDER BY weight DESC
LIMIT 50000
MERGE (u1)-[sim:SIMILAR]-(u2)
SET sim.weight = weight;

MATCH ()-[sim:SIMILAR]-()
RETURN count(sim) / 2 AS similarEdges;

CALL gds.graph.project(
  'userSimilarity',
  'User',
  { SIMILAR: { orientation: 'UNDIRECTED', properties: 'weight' } }
)
YIELD graphName, nodeCount, relationshipCount;

// Записуємо номер спільноти у вузол, щоб далі порахувати розміри і жанри.
CALL gds.louvain.write(
  'userSimilarity',
  { relationshipWeightProperty: 'weight', writeProperty: 'communityId' }
)
YIELD communityCount, modularity
RETURN communityCount, modularity;

// Розміри спільнот і 10 найбільших кластерів.
MATCH (u:User)
WHERE u.communityId IS NOT NULL
WITH u.communityId AS communityId, count(*) AS size
RETURN communityId, size
ORDER BY size DESC, communityId
LIMIT 10;

MATCH (u:User)
WHERE u.communityId IS NOT NULL
WITH u.communityId AS communityId, count(*) AS size
RETURN count(*) AS communities,
       min(size) AS minSize,
       max(size) AS maxSize,
       avg(size) AS avgSize;

// Три найпопулярніші жанри кожної з 10 найбільших спільнот
// за фільмами, які учасники оцінили на 4 або вище.
MATCH (u:User)
WHERE u.communityId IS NOT NULL
WITH u.communityId AS communityId, count(*) AS size
ORDER BY size DESC, communityId
LIMIT 10
MATCH (member:User {communityId: communityId})-[r:RATED]->(m:Movie)-[:HAS_GENRE]->(g:Genre)
WHERE r.rating >= 4
WITH communityId, size, g.name AS genre, count(*) AS genreHits
ORDER BY communityId, genreHits DESC, genre
WITH communityId, size, collect({genre: genre, hits: genreHits})[0..3] AS topGenres
RETURN communityId, size, topGenres
ORDER BY size DESC, communityId;

CALL gds.graph.drop('userSimilarity');
MATCH ()-[sim:SIMILAR]-() DELETE sim;
MATCH (u:User) REMOVE u.communityId;

// ===========================================================================
// 5.3 Dijkstra на графі схожості
// ===========================================================================

// Перебудовуємо той самий зріз із 50 000 найважчих ребер SIMILAR.
MATCH (u1:User)-[r1:RATED]->(m:Movie)<-[r2:RATED]-(u2:User)
WHERE r1.rating >= 4 AND r2.rating >= 4 AND id(u1) < id(u2)
WITH u1, u2, count(m) AS weight
WITH u1, u2, weight
ORDER BY weight DESC
LIMIT 50000
MERGE (u1)-[sim:SIMILAR]-(u2)
SET sim.weight = weight,
    sim.cost = 1.0 / weight;

// Dijkstra трактує вагу як відстань, тож сильніший зв'язок отримує меншу вартість.
CALL gds.graph.project(
  'userGraph',
  'User',
  { SIMILAR: { orientation: 'UNDIRECTED', properties: 'cost' } }
)
YIELD graphName, nodeCount, relationshipCount;

// Кілька пар, зокрема 1–2. Якщо після обрізання 50 000 ребер пара не зв'язана,
// OPTIONAL CALL лишає порожній шлях замість того, щоб відкинути рядок.
UNWIND [
  {source: 1, target: 2},
  {source: 1, target: 10},
  {source: 10, target: 3259},
  {source: 1501, target: 3259},
  {source: 1246, target: 4411},
  {source: 4277, target: 4169}
] AS pair
MATCH (source:User {userId: pair.source}), (target:User {userId: pair.target})
OPTIONAL CALL gds.shortestPath.dijkstra.stream('userGraph', {
  sourceNode: source,
  targetNode: target,
  relationshipWeightProperty: 'cost'
})
YIELD nodeIds, totalCost
RETURN pair.source AS source,
       pair.target AS target,
       [nodeId IN nodeIds | gds.util.asNode(nodeId).userId] AS pathUserIds,
       CASE WHEN nodeIds IS NULL THEN NULL ELSE size(nodeIds) - 2 END AS intermediateUsers,
       totalCost
ORDER BY source, target;

CALL gds.graph.drop('userGraph');
MATCH ()-[sim:SIMILAR]-() DELETE sim;


