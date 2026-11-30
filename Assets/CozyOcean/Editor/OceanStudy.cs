using System.IO;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;
using UnityEngine.SceneManagement;

namespace SU.Ocean.Editor
{
    public static class OceanStudy
    {
        const string Root = "Assets/CozyOcean/";
        const string Example = Root + "OceanStudy.unity";

        [MenuItem("Tools/Cozy Ocean/Create or preview water study %#&o")]
        public static void Preview()
        {
            var previous = SceneManager.GetActiveScene();
            var study = SceneManager.GetSceneByPath(Example);
            bool opened = !study.isLoaded;
            if (opened)
                study = File.Exists(Example) ? EditorSceneManager.OpenScene(Example, OpenSceneMode.Additive)
                    : EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Additive);
            var originalMask = EditorSceneManager.GetSceneCullingMask(study);
            try
            {
                EditorSceneManager.SetSceneCullingMask(study, EditorSceneManager.CalculateAvailableSceneCullingMask());
                SceneManager.SetActiveScene(study);
                if (string.IsNullOrEmpty(study.path))
                {
                    Build();
                    EditorSceneManager.SaveScene(study, Example);
                }
                foreach (var root in study.GetRootGameObjects())
                    if (root.TryGetComponent(out Camera camera)) Capture(camera);
            }
            finally
            {
                EditorSceneManager.SetSceneCullingMask(study, originalMask);
                if (previous.isLoaded) SceneManager.SetActiveScene(previous);
                if (opened) EditorSceneManager.CloseScene(study, true);
            }
        }

        static Material Paint(string label, string hex)
        {
            string path = Root + "Study Props/" + label + ".mat";
            var paint = AssetDatabase.LoadAssetAtPath<Material>(path);
            if (paint) return paint;
            paint = new Material(Shader.Find("Universal Render Pipeline/Lit"));
            ColorUtility.TryParseHtmlString("#" + hex, out var color);
            paint.SetColor("_BaseColor", color);
            paint.SetFloat("_Smoothness", 0.05f);
            AssetDatabase.CreateAsset(paint, path);
            return paint;
        }

        static GameObject Prop(string name, PrimitiveType shape, Vector3 position, Vector3 scale, Material material)
        {
            var obj = GameObject.CreatePrimitive(shape);
            obj.name = name;
            obj.transform.position = position;
            obj.transform.localScale = scale;
            obj.GetComponent<Renderer>().sharedMaterial = material;
            return obj;
        }

        static void Build()
        {
            if (!AssetDatabase.IsValidFolder(Root + "Study Props"))
                AssetDatabase.CreateFolder("Assets/CozyOcean", "Study Props");
            var sea = AssetDatabase.LoadAssetAtPath<Material>(Root + "Turquoise Lagoon.mat");
            if (!sea)
            {
                sea = new Material(Shader.Find("SU/Cozy Ocean"));
                AssetDatabase.CreateAsset(sea, Root + "Turquoise Lagoon.mat");
            }
            var rose = Paint("Rose", "FC8EA5");
            var plum = Paint("Plum", "824C70");
            var blush = Paint("Blush", "FFCABC");
            var sand = Paint("Sand", "FFE4AC");
            var stone = Paint("Stone", "8896A2");
            var water = Prop("Water", PrimitiveType.Plane, Vector3.zero, new Vector3(55,1,55), sea);
            water.layer = LayerMask.NameToLayer("Water");
            water.AddComponent<OceanPlanarReflection>();
            Prop("Sandbank",PrimitiveType.Sphere,new Vector3(0,-0.4f,10),new Vector3(12,1.6f,5),sand);
            var house = new GameObject("Pink boathouse").transform;
            house.position = new Vector3(0,0.3f,10);
            void Part(string name, Vector3 pos, Vector3 size, Material mat, float angle = 0)
            {
                var part = Prop(name, PrimitiveType.Cube, Vector3.zero, size, mat).transform;
                part.SetParent(house, false);
                part.localPosition = pos;
                part.localRotation = Quaternion.Euler(0,0,angle);
            }
            Part("Facade",new Vector3(0,1.1f,0),new Vector3(3.8f,2.2f,3),rose);
            Part("Gable",new Vector3(0,2.18f,0),new Vector3(2.68f,2.68f,2.98f),rose,45);
            Part("West roof",new Vector3(-1.04f,3.05f,0),new Vector3(2.93f,0.16f,3.45f),plum,45);
            Part("East roof",new Vector3(1.04f,3.05f,0),new Vector3(2.93f,0.16f,3.45f),plum,-45);
            Part("Door",new Vector3(-0.42f,0.84f,-1.51f),new Vector3(0.88f,1.68f,0.06f),plum);
            Part("Window",new Vector3(0.88f,1.42f,-1.52f),new Vector3(0.68f,0.66f,0.06f),blush);
            house.rotation = Quaternion.Euler(0,-18,0);
            var rock = Prop("Shore rock",PrimitiveType.Sphere,new Vector3(3.85f,0.04f,5.8f),new Vector3(2.1f,1.52f,1.5f),stone);
            rock.transform.rotation = Quaternion.Euler(12,24,-14);
            Prop("Small shore rock",PrimitiveType.Sphere,new Vector3(-4.3f,0,7.1f),new Vector3(1.3f,0.86f,1),stone);
            var sun = new GameObject("Afternoon sun").AddComponent<Light>();
            sun.type = LightType.Directional;
            sun.transform.rotation = Quaternion.Euler(45,-32,0);
            sun.intensity = 1.35f;
            RenderSettings.ambientMode = AmbientMode.Flat;
            RenderSettings.ambientLight = new Color(0.82f,0.82f,0.88f);
            var cam = new GameObject("Study Camera").AddComponent<Camera>();
            cam.tag = "MainCamera";
            cam.transform.position = new Vector3(0,2.15f,-11.5f);
            cam.transform.LookAt(new Vector3(0,0.95f,9));
            cam.fieldOfView = 43;
            cam.farClipPlane = 350;
            cam.clearFlags = CameraClearFlags.SolidColor;
            cam.backgroundColor = new Color(0.65f,0.90f,0.94f);
            cam.GetUniversalAdditionalCameraData().requiresDepthTexture = true;
        }

        static void Capture(Camera camera)
        {
            var target = RenderTexture.GetTemporary(1280,720,24,RenderTextureFormat.ARGB32);
            var previous = RenderTexture.active;
            var originalTarget = camera.targetTexture;
            var originalCameraMask = camera.overrideSceneCullingMask;
            camera.overrideSceneCullingMask = EditorSceneManager.GetSceneCullingMask(camera.gameObject.scene);
            var pixels = new Texture2D(1280,720,TextureFormat.RGB24,false);
            try
            {
                camera.targetTexture = target;
                RenderPipeline.SubmitRenderRequest(camera, new UniversalRenderPipeline.SingleCameraRequest { destination = target });
                RenderTexture.active = target;
                pixels.ReadPixels(new Rect(0,0,1280,720),0,0);
                pixels.Apply();
                File.WriteAllBytes("OceanStudy.png", pixels.EncodeToPNG());
                Debug.Log("Cozy Ocean preview saved to OceanStudy.png");
            }
            finally
            {
                camera.overrideSceneCullingMask = originalCameraMask;
                camera.targetTexture = originalTarget;
                RenderTexture.active = previous;
                RenderTexture.ReleaseTemporary(target);
                Object.DestroyImmediate(pixels);
            }
        }
    }
}

