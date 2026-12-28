using UnityEngine;

namespace MonkeyWar
{
    /// <summary>
    /// Shots are checked against simple shapes instead of colliders, so monkeys never
    /// become something your climbing hands can grab or get stuck on.
    /// </summary>
    public static class HitMath
    {
        /// <summary>Distance along the ray to a sphere, or -1 for a miss. direction must be length 1.</summary>
        public static float RaySphere(Vector3 origin, Vector3 direction, Vector3 center, float radius)
        {
            Vector3 toCenter = center - origin;
            float outside = toCenter.sqrMagnitude - radius * radius;
            if (outside <= 0f) return 0f;
            float along = Vector3.Dot(toCenter, direction);
            if (along <= 0f) return -1f;
            float inside = along * along - outside;
            return inside < 0f ? -1f : along - Mathf.Sqrt(inside);
        }

        /// <summary>A body is a row of overlapping spheres from bottom to top.</summary>
        public static float RayBody(Vector3 origin, Vector3 direction, Vector3 bottom, Vector3 top, float radius)
        {
            const int Spheres = 5;
            float best = -1f;
            for (int i = 0; i < Spheres; i++)
            {
                float t = RaySphere(origin, direction, Vector3.Lerp(bottom, top, i / (Spheres - 1f)), radius);
                if (t >= 0f && (best < 0f || t < best)) best = t;
            }
            return best;
        }

        /// <summary>Full damage at the center of a blast, a quarter at the edge, none outside.</summary>
        public static float BlastDamage(float damage, float distance, float radius)
        {
            return distance >= radius ? 0f : damage * (1f - 0.75f * distance / radius);
        }
    }
}
