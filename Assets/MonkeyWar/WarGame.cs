using System.Collections.Generic;
using UnityEngine;
using UnityEngine.AI;

namespace MonkeyWar
{
    /// <summary>
    /// Runs the match: black monkeys against white monkeys. It starts by itself when the
    /// climbing scene loads, so nothing has to be added to the scene.
    /// </summary>
    public class WarGame : MonoBehaviour
    {
        public const int TeamSize = 5;      // you count as one of them
        public const int PointsToWin = 30;
        const float RestartDelay = 8f;
        const float TeamChangeDelay = 5f;   // changing team heals you, so it can't be spammed

        public static WarGame Instance { get; private set; }

        public readonly List<Soldier> Soldiers = new List<Soldier>();
        public bool Playing { get; private set; }
        public string Banner { get; private set; }
        public string ScoreLine { get { return "BLACK " + scores[0] + "  -  " + scores[1] + " WHITE"; } }

        readonly int[] scores = new int[2];
        readonly TextMesh[] boards = new TextMesh[2];
        NavMeshDataInstance walkable;
        float restartAt, nextTeamChange;
        int nextSpawn;

        static readonly float[] SpawnX = { 0f, -5f, 5f, -11f, 11f };

        // x, z and size of each piece of cover. All of it can be climbed.
        static readonly Vector3[] Cover =
        {
            new Vector3(-4f, -14f, 1.4f), new Vector3(4f, -14f, 1.4f),
            new Vector3(-12f, -12f, 1.8f), new Vector3(3.5f, -8f, 1.2f),
            new Vector3(-3.5f, -5f, 1.6f), new Vector3(3f, 0f, 1.8f),
            new Vector3(-3.5f, 3f, 1.4f), new Vector3(-14f, 2f, 1.8f),
            new Vector3(15f, 2f, 1.8f), new Vector3(5f, 9f, 1.2f),
            new Vector3(-13f, 7f, 1.2f), new Vector3(4f, 15.5f, 1.4f),
            new Vector3(-4f, 15.5f, 1.4f), new Vector3(13f, 13f, 1.8f)
        };

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
        static void StartItself()
        {
            GameObject player = GameObject.Find("Player");
            GameObject floor = GameObject.Find("Floor");
            GameObject rightHand = GameObject.Find("Right hand");
            Transform head = Child(player, "Head");
            Transform right = Child(player, "Right controller");
            Transform left = Child(player, "Left controller");
            if (floor == null || rightHand == null || head == null || right == null || left == null)
            {
                Debug.LogWarning("Monkey War: this doesn't look like the ClimbBase scene, so the war was not started.");
                return;
            }

            Models.Setup(floor.GetComponent<Renderer>().sharedMaterial);
            var made = new GameObject("Monkey War");
            made.AddComponent<Effects>();
            made.AddComponent<WarGame>().Begin(player, head, rightHand.transform, right, left);
        }

        static Transform Child(GameObject parent, string name)
        {
            return parent == null ? null : parent.transform.Find(name);
        }

        void Begin(GameObject player, Transform head, Transform rightHand, Transform right, Transform left)
        {
            Instance = this;
            Banner = "";
            Playing = true;
            BuildCover();
            BuildWalkableArea();
            BuildBoards();

            PlayerSoldier you = player.AddComponent<PlayerSoldier>();
            you.Setup(head, rightHand, right, left);
            Soldiers.Add(you);

            for (int i = 0; i < TeamSize; i++)
            {
                // Each team gets one RPG; the rest carry ARs and pistols.
                WeaponKind kind = i == 0 ? WeaponKind.RPG : i % 2 == 1 ? WeaponKind.AR : WeaponKind.Pistol;
                Soldiers.Add(BotMonkey.Create(Team.White, kind));
                if (i < TeamSize - 1) Soldiers.Add(BotMonkey.Create(Team.Black, kind));
            }
        }

        void OnDestroy() { walkable.Remove(); }

        void BuildCover()
        {
            foreach (Vector3 spot in Cover)
            {
                MeshRenderer crate = Models.Shape(transform, PrimitiveType.Cube, Paint.Crate);
                crate.name = "Crate";
                crate.transform.position = new Vector3(spot.x, spot.z / 2f, spot.y);
                crate.transform.localScale = Vector3.one * spot.z;
                crate.gameObject.AddComponent<BoxCollider>();
            }
            Physics.SyncTransforms();
        }

        void BuildWalkableArea()
        {
            var area = new Bounds(new Vector3(0f, 4f, 0f), new Vector3(44f, 12f, 44f));
            var sources = new List<NavMeshBuildSource>();
            NavMeshBuilder.CollectSources(area, Combat.WorldMask, NavMeshCollectGeometry.PhysicsColliders, 0,
                new List<NavMeshBuildMarkup>(), sources);
            // The round pillars use mesh colliders, which a build may not be able to read, so block them out as boxes.
            foreach (MeshCollider pillar in FindObjectsByType<MeshCollider>(FindObjectsSortMode.None))
            {
                if (pillar.gameObject.layer != 0) continue;
                sources.Add(new NavMeshBuildSource
                {
                    shape = NavMeshBuildSourceShape.Box,
                    transform = Matrix4x4.Translate(pillar.bounds.center),
                    size = pillar.bounds.size
                });
            }
            NavMeshBuildSettings settings = NavMesh.GetSettingsByID(0);
            settings.agentRadius = 0.4f;
            settings.agentHeight = 1.3f;
            settings.agentClimb = 0.4f;
            settings.agentSlope = 45f;
            NavMeshData data = NavMeshBuilder.BuildNavMeshData(settings, sources, area, Vector3.zero, Quaternion.identity);
            walkable = NavMesh.AddNavMeshData(data);
        }

        void BuildBoards()
        {
            for (int i = 0; i < boards.Length; i++)
            {
                bool north = i == 0;
                TextMesh board = Models.Text("Scoreboard", 0.14f, Color.white);
                board.transform.SetParent(transform, false);
                board.transform.position = new Vector3(0f, 6f, north ? 19.9f : -19.9f);
                board.transform.rotation = Quaternion.Euler(0f, north ? 0f : 180f, 0f);
                boards[i] = board;

                TextMesh help = Models.Text("Controls", 0.05f, Color.white);
                help.transform.SetParent(transform, false);
                help.transform.position = new Vector3(0f, 4.2f, north ? 19.9f : -19.9f);
                help.transform.rotation = board.transform.rotation;
                help.text = "RIGHT TRIGGER shoot     B change gun     X reload     Y change team";
            }
            ShowScore();
        }

        void ShowScore()
        {
            foreach (TextMesh board in boards) board.text = ScoreLine + "\nFIRST TO " + PointsToWin;
        }

        public Vector3 SpawnPoint(Team team)
        {
            float x = SpawnX[nextSpawn++ % SpawnX.Length] + Random.Range(-0.5f, 0.5f);
            return new Vector3(x, 0f, team == Team.Black ? -17.5f : 17.5f);
        }

        public void AddPoint(Team team)
        {
            if (!Playing) return;
            scores[(int)team]++;
            ShowScore();
            if (scores[(int)team] < PointsToWin) return;
            Playing = false;
            Banner = (team == Team.Black ? "BLACK" : "WHITE") + " MONKEYS WIN!";
            restartAt = Time.time + RestartDelay;
        }

        /// <summary>You trade places with one bot, so the teams stay even.</summary>
        public void SwapPlayerTeam(PlayerSoldier player)
        {
            if (!player.Alive || Time.time < nextTeamChange) return;
            nextTeamChange = Time.time + TeamChangeDelay;
            Team from = player.Team;
            Team to = from == Team.Black ? Team.White : Team.Black;
            foreach (Soldier soldier in Soldiers)
            {
                var bot = soldier as BotMonkey;
                if (bot == null || bot.Team != to) continue;
                bot.JoinTeam(from);
                break;
            }
            player.SetTeam(to);
            player.Spawn();
        }

        void Update()
        {
            if (Playing || Time.time < restartAt) return;
            scores[0] = scores[1] = 0;
            Banner = "";
            Playing = true;
            ShowScore();
            foreach (Soldier soldier in Soldiers) soldier.Spawn();
        }
    }
}
