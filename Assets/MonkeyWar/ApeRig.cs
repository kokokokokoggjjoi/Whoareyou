using System;
using System.Collections.Generic;
using UnityEngine;

namespace MonkeyWar
{
    /// <summary>
    /// A copy of the game's own Ape model for a bot, and the maths that moves its arms.
    /// Positions given to it are in metres from the point on the ground under the ape, facing +z.
    /// </summary>
    public class ApeRig
    {
        // The model's origin is at its neck. This is how high that sits above the ground.
        const float NeckHeight = 0.74f;

        class Arm
        {
            public Transform upper, fore, hand;
            public Quaternion upperRest, foreRest, handRest;
            public Quaternion handFromPalm;     // hand bone rotation when fingers = +z, back of hand = +y
        }

        readonly Transform frame;
        readonly Arm left, right;

        public readonly GameObject Model;

        public ApeRig(GameObject source, Transform frame)
        {
            this.frame = frame;
            Model = UnityEngine.Object.Instantiate(source, frame);
            Model.name = "Ape";
            // The player's ape is moved by your controllers. This copy must not be.
            foreach (MonoBehaviour script in Model.GetComponentsInChildren<MonoBehaviour>(true))
                UnityEngine.Object.DestroyImmediate(script);
            Model.transform.localPosition = Vector3.up * NeckHeight;
            Model.transform.localRotation = Quaternion.identity;
            Model.SetActive(true);

            SkinnedMeshRenderer body = null;
            foreach (Transform part in Model.GetComponentsInChildren<Transform>(true))
            {
                part.gameObject.layer = 0;      // the player's own head is on a layer the camera hides
                var skin = part.GetComponent<SkinnedMeshRenderer>();
                if (skin == null) continue;
                part.gameObject.SetActive(true);
                skin.enabled = true;
                if (body == null || skin.bones.Length > body.bones.Length) body = skin;
            }

            RestoreRestPose(body);
            foreach (SkinnedMeshRenderer skin in Model.GetComponentsInChildren<SkinnedMeshRenderer>())
            {
                skin.updateWhenOffscreen = false;
                skin.localBounds = new Bounds(Vector3.zero, Vector3.one * 2.5f);
            }

            var bones = new Dictionary<string, Transform>();
            foreach (Transform bone in body.bones) bones[bone.name] = bone;
            left = MakeArm(bones, "L", Vector3.left);
            right = MakeArm(bones, "R", Vector3.right);

            // Close the right hand around the gun's grip. It stays closed.
            Pose(right, new Vector3(0.17f, 0.6f, 0.33f), new Vector3(0.6f, -1f, -0.2f), Vector3.forward, Vector3.right);
            Vector3 hinge = Vector3.Cross(frame.right, frame.forward);
            foreach (string number in new[] { "026", "027", "028", "030", "031", "032", "034", "035" })
            {
                Transform joint;
                if (bones.TryGetValue("Bone." + number, out joint))
                    joint.rotation = Quaternion.AngleAxis(55f, hinge) * joint.rotation;
            }
        }

        // The player may already have moved these bones, so go back to how the model was made.
        static void RestoreRestPose(SkinnedMeshRenderer body)
        {
            Transform[] bones = body.bones;
            Matrix4x4[] bind = body.sharedMesh.bindposes;
            var order = new int[bones.Length];
            var depth = new int[bones.Length];
            for (int i = 0; i < bones.Length; i++)
            {
                order[i] = i;
                for (Transform t = bones[i]; t != null; t = t.parent) depth[i]++;
            }
            Array.Sort(depth, order);           // parents before children
            foreach (int i in order)
            {
                Matrix4x4 rest = body.transform.localToWorldMatrix * bind[i].inverse;
                bones[i].SetPositionAndRotation(rest.GetColumn(3), rest.rotation);
            }
        }

        Arm MakeArm(Dictionary<string, Transform> bones, string side, Vector3 outward)
        {
            var arm = new Arm
            {
                upper = bones["UpperArm." + side],
                fore = bones["Forearm." + side],
                hand = bones["Hand." + side]
            };
            arm.upperRest = arm.upper.localRotation;
            arm.foreRest = arm.fore.localRotation;
            arm.handRest = arm.hand.localRotation;
            // At rest the arms are straight out to the sides with the palms down.
            Quaternion palm = frame.rotation * Quaternion.LookRotation(outward, Vector3.up);
            arm.handFromPalm = Quaternion.Inverse(palm) * arm.hand.rotation;
            return arm;
        }

        public void RightHand(Vector3 place, Vector3 fingers, Vector3 backOfHand)
        {
            Pose(right, place, new Vector3(0.6f, -1f, -0.2f), fingers, backOfHand);
        }

        public void LeftHand(Vector3 place)
        {
            Pose(left, place, new Vector3(-1f, 0.2f, -0.4f), new Vector3(-0.2f, 0f, 1f), Vector3.up);
        }

        // Two bones reaching for a point, with the elbow bending toward "elbow".
        void Pose(Arm arm, Vector3 place, Vector3 elbow, Vector3 fingers, Vector3 back)
        {
            // Starting from rest every time stops small twists from adding up.
            arm.upper.localRotation = arm.upperRest;
            arm.fore.localRotation = arm.foreRest;
            arm.hand.localRotation = arm.handRest;

            Vector3 shoulder = arm.upper.position;
            float a = Vector3.Distance(shoulder, arm.fore.position);
            float b = Vector3.Distance(arm.fore.position, arm.hand.position);
            Vector3 reach = frame.TransformPoint(place) - shoulder;
            float d = Mathf.Clamp(reach.magnitude, Mathf.Abs(a - b) + 0.02f, (a + b) * 0.995f);
            Vector3 along = reach.normalized;
            float x = (a * a - b * b + d * d) / (2f * d);
            float h = Mathf.Sqrt(Mathf.Max(0f, a * a - x * x));
            Vector3 bend = Vector3.ProjectOnPlane(frame.TransformDirection(elbow), along).normalized;
            Vector3 elbowAt = shoulder + along * x + bend * h;
            Vector3 handAt = shoulder + along * d;

            arm.upper.rotation = Quaternion.FromToRotation(arm.fore.position - shoulder, elbowAt - shoulder) * arm.upper.rotation;
            arm.fore.rotation = Quaternion.FromToRotation(arm.hand.position - arm.fore.position, handAt - arm.fore.position) * arm.fore.rotation;
            arm.hand.rotation = frame.rotation * Quaternion.LookRotation(fingers, back) * arm.handFromPalm;
        }
    }

    /// <summary>Swaps the ape's textures for black or white ones. The model is untouched.</summary>
    public static class ApeSkin
    {
        static readonly string[] Parts = { "Ape_Fur", "Ape_Chest", "Ape_Face" };
        static readonly Dictionary<string, Material> made = new Dictionary<string, Material>();

        public static void Forget() { made.Clear(); }

        public static void Wear(GameObject ape, Team team)
        {
            foreach (SkinnedMeshRenderer skin in ape.GetComponentsInChildren<SkinnedMeshRenderer>(true))
            {
                Material[] materials = skin.sharedMaterials;
                for (int i = 0; i < materials.Length; i++) materials[i] = Recolored(materials[i], team);
                skin.sharedMaterials = materials;
            }
        }

        static Material Recolored(Material old, Team team)
        {
            if (old == null) return null;
            foreach (string part in Parts)
            {
                if (!old.name.StartsWith(part)) continue;
                string name = part + "_" + team;
                Material material;
                if (made.TryGetValue(name, out material)) return material;
                var texture = Resources.Load<Texture2D>("MonkeyWar/" + name);
                if (texture == null)
                {
                    Debug.LogWarning("Monkey War: missing texture Resources/MonkeyWar/" + name);
                    return old;
                }
                material = new Material(old) { name = name, mainTexture = texture };
                made[name] = material;
                return material;
            }
            return old;     // some other animal
        }
    }
}
