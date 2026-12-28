namespace MonkeyWar
{
    public enum WeaponKind { Pistol, AR, RPG }

    /// <summary>The numbers for one gun. Change these to rebalance the game.</summary>
    public class WeaponStats
    {
        public WeaponKind kind;
        public string name;
        public float damage;
        public float headshotMultiplier = 2f;
        public float secondsBetweenShots;
        public bool automatic;
        public int magazine;
        public float reloadSeconds;
        public float spreadDegrees;
        public float range = 80f;
        public float rocketSpeed;    // 0 = the bullet hits instantly
        public float blastRadius;
        public float botRange;       // how close bots like to be

        public static readonly WeaponStats[] All =
        {
            new WeaponStats
            {
                kind = WeaponKind.Pistol, name = "PISTOL", damage = 28f, secondsBetweenShots = 0.18f,
                magazine = 12, reloadSeconds = 1.1f, spreadDegrees = 0.4f, botRange = 9f
            },
            new WeaponStats
            {
                kind = WeaponKind.AR, name = "AR", damage = 14f, secondsBetweenShots = 0.1f, automatic = true,
                magazine = 30, reloadSeconds = 1.8f, spreadDegrees = 1.4f, botRange = 14f
            },
            new WeaponStats
            {
                kind = WeaponKind.RPG, name = "RPG", damage = 120f, headshotMultiplier = 1f, secondsBetweenShots = 0.5f,
                magazine = 1, reloadSeconds = 2.6f, rocketSpeed = 20f, blastRadius = 4f, botRange = 16f
            }
        };

        public static WeaponStats Get(WeaponKind kind) { return All[(int)kind]; }
    }

    /// <summary>Ammo, fire rate and reloading for one gun being carried.</summary>
    public class WeaponState
    {
        public readonly WeaponStats stats;
        public int Ammo { get; private set; }
        public bool Reloading { get; private set; }

        float nextShot;
        float reloadDone;

        public WeaponState(WeaponStats stats)
        {
            this.stats = stats;
            Ammo = stats.magazine;
        }

        /// <summary>Call every frame. Returns true once, when a reload finishes.</summary>
        public bool Tick(float now)
        {
            if (!Reloading || now < reloadDone) return false;
            Reloading = false;
            Ammo = stats.magazine;
            return true;
        }

        /// <summary>Returns true if a shot leaves the gun now.</summary>
        public bool TryFire(float now, bool held, bool pressed)
        {
            if (Reloading || Ammo <= 0 || now < nextShot) return false;
            if (!(stats.automatic ? held : pressed)) return false;
            Ammo--;
            nextShot = now + stats.secondsBetweenShots;
            if (Ammo == 0) StartReload(now);
            return true;
        }

        public bool StartReload(float now)
        {
            if (Reloading || Ammo >= stats.magazine) return false;
            Reloading = true;
            reloadDone = now + stats.reloadSeconds;
            return true;
        }

        /// <summary>Putting a gun away cancels its reload; it starts over when drawn empty.</summary>
        public void CancelReload() { Reloading = false; }

        public void Refill()
        {
            Reloading = false;
            Ammo = stats.magazine;
            nextShot = 0f;
        }
    }
}
