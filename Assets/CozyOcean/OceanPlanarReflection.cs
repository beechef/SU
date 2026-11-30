using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;

namespace SU.Ocean
{
    [ExecuteAlways, DisallowMultipleComponent, RequireComponent(typeof(Renderer))]
    public sealed class OceanPlanarReflection : MonoBehaviour
    {
        [Tooltip("Objects above the water that appear in the mirror. The Water layer is always excluded.")]
        public LayerMask reflectedLayers = ~0;
        [Range(0.25f, 1f)] public float resolutionScale = 0.65f;

        Camera mirror;
        RenderTexture target;
        Renderer surface;
        MaterialPropertyBlock properties;
        static bool renderingMirror;
        static readonly int TextureId = Shader.PropertyToID("_OceanMirror");
        static readonly int MatrixId = Shader.PropertyToID("_OceanMirrorVP");
        static readonly int ReadyId = Shader.PropertyToID("_OceanMirrorReady");
        static readonly int TideOffsetId = Shader.PropertyToID("_OceanTideOffset");
        static readonly int TideHeightId = Shader.PropertyToID("_TideHeight");
        static readonly int TidePeriodId = Shader.PropertyToID("_TidePeriod");
        static readonly int IntensityId = Shader.PropertyToID("_WaveIntensity");

        void OnEnable()
        {
            surface = GetComponent<Renderer>();
            properties = new MaterialPropertyBlock();
            RenderPipelineManager.beginCameraRendering += BeforeCamera;
        }

        void BeforeCamera(ScriptableRenderContext context, Camera source)
        {
            if (renderingMirror || (source.cameraType != CameraType.Game && source.cameraType != CameraType.SceneView)
                || !surface.enabled || (source.cullingMask & (1 << gameObject.layer)) == 0) return;
            if (source.TryGetComponent(out UniversalAdditionalCameraData data) && data.renderType == CameraRenderType.Overlay) return;
            var material = surface.sharedMaterial;
            if (!material || !material.HasProperty(TideHeightId)) return;
            double clock = Application.isPlaying ? Time.timeAsDouble : Time.realtimeSinceStartupAsDouble;
            float period = Mathf.Max(1, material.GetFloat(TidePeriodId));
            float tide = (float)System.Math.Sin((clock % period) * 2 * System.Math.PI / period)
                * material.GetFloat(TideHeightId) * material.GetFloat(IntensityId);
            var waterline = transform.position + Vector3.up * tide;
            if (source.transform.position.y <= waterline.y) return;
            if (!mirror)
            {
                var go = new GameObject("Ocean mirror camera") { hideFlags = HideFlags.HideAndDontSave };
                mirror = go.AddComponent<Camera>();
                mirror.enabled = false;
                var settings = go.AddComponent<UniversalAdditionalCameraData>();
                settings.renderPostProcessing = false;
                settings.requiresDepthOption = CameraOverrideOption.Off;
                settings.requiresColorOption = CameraOverrideOption.Off;
            }
            int w = Mathf.Max(16, Mathf.RoundToInt(source.pixelWidth * resolutionScale));
            int h = Mathf.Max(16, Mathf.RoundToInt(source.pixelHeight * resolutionScale));
            if (!target || target.width != w || target.height != h)
            {
                ReleaseTarget();
                target = new RenderTexture(w, h, 24, RenderTextureFormat.ARGB32)
                {
                    name = "Cozy ocean reflection", hideFlags = HideFlags.HideAndDontSave,
                    filterMode = FilterMode.Bilinear, wrapMode = TextureWrapMode.Clamp
                };
                target.Create();
            }

            mirror.CopyFrom(source);
#if UNITY_EDITOR
            mirror.overrideSceneCullingMask = source.overrideSceneCullingMask;
#endif
            mirror.enabled = false;
            mirror.targetTexture = target;
            mirror.rect = new Rect(0, 0, 1, 1);
            mirror.useOcclusionCulling = false;
            mirror.clearFlags = CameraClearFlags.SolidColor;
            mirror.backgroundColor = Color.black;
            mirror.cullingMask = reflectedLayers & source.cullingMask & ~LayerMask.GetMask("Water");
            var pos = source.transform.position;
            pos.y = 2 * waterline.y - pos.y;
            var rotation = Quaternion.LookRotation(Vector3.Reflect(source.transform.forward, Vector3.up),
                Vector3.Reflect(source.transform.up, Vector3.up));
            mirror.transform.SetPositionAndRotation(pos, rotation);
            mirror.ResetWorldToCameraMatrix();
            mirror.projectionMatrix = source.projectionMatrix;
            var view = mirror.worldToCameraMatrix;
            var normal = view.MultiplyVector(Vector3.up).normalized;
            var planePoint = view.MultiplyPoint(waterline + Vector3.up * 0.008f);
            mirror.projectionMatrix = mirror.CalculateObliqueMatrix(new Vector4(normal.x, normal.y, normal.z,
                -Vector3.Dot(normal, planePoint)));

            renderingMirror = true;
            bool wasHidden = surface.forceRenderingOff;
            try
            {
                surface.forceRenderingOff = true;
                RenderPipeline.SubmitRenderRequest(mirror, new UniversalRenderPipeline.SingleCameraRequest { destination = target });
            }
            finally
            {
                surface.forceRenderingOff = wasHidden;
                renderingMirror = false;
            }
            surface.GetPropertyBlock(properties);
            properties.SetFloat(TideOffsetId, tide);
            properties.SetTexture(TextureId, target);
            properties.SetMatrix(MatrixId, mirror.projectionMatrix * view);
            properties.SetFloat(ReadyId, 1);
            surface.SetPropertyBlock(properties);
        }

        void ReleaseTarget()
        {
            if (!target) return;
            if (mirror) mirror.targetTexture = null;
            target.Release();
            Dispose(target);
        }

        static void Dispose(Object item)
        {
            if (Application.isPlaying) Destroy(item);
            else DestroyImmediate(item);
        }

        void OnDisable()
        {
            RenderPipelineManager.beginCameraRendering -= BeforeCamera;
            if (surface && properties != null)
            {
                surface.GetPropertyBlock(properties);
                properties.SetFloat(ReadyId, 0);
                surface.SetPropertyBlock(properties);
            }
            ReleaseTarget();
            if (mirror) Dispose(mirror.gameObject);
        }
    }
}

