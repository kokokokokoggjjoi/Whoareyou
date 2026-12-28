using UnityEngine;

namespace MonkeyWar
{
    public class Rocket : MonoBehaviour
    {
        const float Lifetime = 5f;

        Soldier shooter;
        WeaponStats weapon;
        float expires;
        float nextPuff;

        public static void Launch(Soldier shooter, WeaponStats weapon, Vector3 position, Vector3 direction)
        {
            Transform made = Models.Build("Rocket", null, position, Models.Rocket);
            made.rotation = Quaternion.LookRotation(direction);
            Rocket rocket = made.gameObject.AddComponent<Rocket>();
            rocket.shooter = shooter;
            rocket.weapon = weapon;
            rocket.expires = Time.time + Lifetime;
        }

        void Update()
        {
            if (!WarGame.Instance.Playing)
            {
                Destroy(gameObject);
                return;
            }

            float step = weapon.rocketSpeed * Time.deltaTime;
            float distance;
            bool head;
            Combat.Trace(shooter, transform.position, transform.forward, step, out distance, out head);
            bool hit = distance < step;
            // Stop just short of a wall, so the blast isn't hidden behind it.
            transform.position += transform.forward * (hit ? Mathf.Max(0f, distance - 0.05f) : step);

            if (hit || Time.time > expires)
            {
                Combat.Explode(shooter, weapon, transform.position);
                Destroy(gameObject);
                return;
            }

            if (Time.time < nextPuff) return;
            nextPuff = Time.time + 0.04f;
            Effects.Instance.Puff(transform.position - transform.forward * 0.25f);
        }
    }
}
