using System.Collections.Generic;
using UnityEngine;
using UnityEngine.AI;
using UnityEngine.SceneManagement;

namespace MonkeyWar
{
    /// <summary>
    /// Runs the match: black monkeys against white monkeys. It starts by itself when the
    /// game's scene loads, so nothing has to be added to the scene.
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
        TextMesh board;
        Transform viewer;
        NavMeshDataInstance walkable;
        float restartAt, nextTeamChange;
        int nextSpawn;

        static readonly float[] SpawnX = { 0f, -6f, 6f, -12f, 12f };

        // Half the cover: x, z and size. The other half is the same turned around, so it's fair.
        static readonly Vector3[] Cover =
        {
            new Vector3(-4f, -21f, 1.3f), new Vector3(7f, -20f, 1.3f),
            new Vector3(-14f, -16f, 1.7f), new Vector3(15f, -14f, 1.5f),
            new Vector3(-7f, -9f, 1.5f), new Vector3(5f, -7f, 1.7f),
            new Vector3(-16f, -4f, 1.4f), new Vector3(-2f, -2.5f, 1.5f)
        };

        public GameObject ApeModel { get; private set; }
        /// <summary>Your own ape, and the one you see in the mirror.</summary>
        public readonly List<GameObject> PlayerApes = new List<GameObject>();
        Collider ground;

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
        static void StartItself()
        {
            GameObject player = null, rightHand = null, ape = null, mirrorApe = null, plains = null;
            foreach (GameObject thing in SceneManager.GetActiveScene().GetRootGameObjects())
            {
                switch (thing.name)
                {
                    case "Player": player = thing; break;
                    case "Right hand": rightHand = thing; break;
                    case "Ape": ape = thing; break;
                    case "Ape in the mirror": mirrorApe = thing; break;
                    case "Plains": plains = thing; break;
                }
            }
            Transform head = Child(player, "Head");
            Transform right = Child(player, "Right controller");
            Transform left = Child(player, "Left controller");
            Transform middle = Child(plains, "Square 0 0/Ground");
            Collider ground = middle == null ? null : middle.GetComponent<Collider>();
            SkinnedMeshRenderer skin = ape == null ? null : ape.GetComponentInChildren<SkinnedMeshRenderer>(true);
            if (rightHand == null || head == null || right == null || left == null || ground == null || skin == null)
            {
                Debug.LogWarning("Monkey War: this scene doesn't have the Player, Ape and Plains it needs, so the war was not started.");
                return;
            }

            Models.Setup(skin.sharedMaterials[0]);
            ApeSkin.Forget();
            var made = new GameObject("Monkey War");
            made.AddComponent<Effects>();
            WarGame game = made.AddComponent<WarGame>();
            game.ground = ground;
            game.ApeModel = ape;
            game.PlayerApes.Add(ape);
            if (mirrorApe != null) game.PlayerApes.Add(mirrorApe);
            game.Begin(player, head, rightHand.transform, right, left);
        }

        static Transform Child(GameObject parent, string path)
        {
            return parent == null ? null : parent.transform.Find(path);
        }

        void Begin(GameObject player, Transform head, Transform rightHand, Transform right, Transform left)
        {
            Instance = this;
            viewer = head;
            Banner = "";
            Playing = true;
            BuildCover();
            BuildWalkableArea();
            BuildBoard();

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

        float GroundHeight(float x, float z)
        {
            RaycastHit hit;
            return ground.Raycast(new Ray(new Vector3(x, 50f, z), Vector3.down), out hit, 100f) ? hit.point.y : 0f;
        }

        void BuildCover()
        {
            foreach (Vector3 spot in Cover)
            {
                Crate(spot.x, spot.y, spot.z);
                Crate(-spot.x, -spot.y, spot.z);
            }
            Physics.SyncTransforms();
        }

        void Crate(float x, float z, float size)
        {
            MeshRenderer crate = Models.Shape(transform, PrimitiveType.Cube, Paint.Crate);
            crate.name = "Crate";
            // Sunk in a little, so no gap shows on a slope.
            crate.transform.position = new Vector3(x, GroundHeight(x, z) + size / 2f - 0.2f, z);
            crate.transform.localScale = Vector3.one * size;
            crate.gameObject.AddComponent<BoxCollider>();
        }

        // Works out where bots can go on the middle square of the plains.
        void BuildWalkableArea()
        {
            var area = new Bounds(Vector3.zero, new Vector3(76f, 24f, 76f));
            var sources = new List<NavMeshBuildSource>();
            NavMeshBuilder.CollectSources(area, Combat.WorldMask, NavMeshCollectGeometry.PhysicsColliders, 0,
                new List<NavMeshBuildMarkup>(), sources);
            NavMeshBuildSettings settings = NavMesh.GetSettingsByID(0);
            settings.agentRadius = 0.4f;
            settings.agentHeight = 1f;
            settings.agentClimb = 0.4f;
            settings.agentSlope = 45f;
            settings.overrideVoxelSize = true;
            settings.voxelSize = 0.16f;         // coarse enough to build quickly on a headset
            NavMeshData data = NavMeshBuilder.BuildNavMeshData(settings, sources, area, Vector3.zero, Quaternion.identity);
            walkable = NavMesh.AddNavMeshData(data);
        }

        void BuildBoard()
        {
            board = Models.Text("Scoreboard", 0.16f, Color.white);
            board.transform.SetParent(transform, false);
            board.transform.position = new Vector3(0f, GroundHeight(0f, 0f) + 8f, 0f);
            ShowScore();
        }

        void ShowScore()
        {
            board.text = ScoreLine + "\nFIRST TO " + PointsToWin;
        }

        public Vector3 SpawnPoint(Team team)
        {
            float x = SpawnX[nextSpawn++ % SpawnX.Length] + Random.Range(-0.5f, 0.5f);
            float z = team == Team.Black ? -26f : 26f;
            var point = new Vector3(x, GroundHeight(x, z), z);
            NavMeshHit clear;    // steps aside if a tree is in the way
            return NavMesh.SamplePosition(point, out clear, 5f, NavMesh.AllAreas) ? clear.position : point;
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
            Vector3 facing = board.transform.position - viewer.position;
            facing.y = 0f;
            if (facing.sqrMagnitude > 1f) board.transform.rotation = Quaternion.LookRotation(facing);

            if (Playing || Time.time < restartAt) return;
            scores[0] = scores[1] = 0;
            Banner = "";
            Playing = true;
            ShowScore();
            foreach (Soldier soldier in Soldiers) soldier.Spawn();
        }
    }
}
