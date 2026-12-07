using Unity.Cinemachine;
using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.Rendering;

// Press V to toggle first/third person on the Starter Assets PlayerArmature.
// First person = zero camera distance at eye height, body hidden but still casting shadows.
public class CameraModeSwitch : MonoBehaviour
{
    public CinemachineThirdPersonFollow follow;
    public bool firstPerson;
    public float eyeHeightOffset = 0.1f;

    Renderer[] bodyRenderers;
    Vector3 tpShoulder;
    float tpDistance, tpSide;

    void Awake()
    {
        if (!follow) follow = FindAnyObjectByType<CinemachineThirdPersonFollow>();
        bodyRenderers = GetComponentsInChildren<Renderer>();
        tpShoulder = follow.ShoulderOffset;
        tpDistance = follow.CameraDistance;
        tpSide = follow.CameraSide;
        Apply();
    }

    void Update()
    {
        if (Keyboard.current?.vKey.wasPressedThisFrame != true) return;
        firstPerson = !firstPerson;
        Apply();
    }

    void Apply()
    {
        follow.ShoulderOffset = firstPerson ? new Vector3(0, eyeHeightOffset, 0) : tpShoulder;
        follow.CameraDistance = firstPerson ? 0 : tpDistance;
        follow.CameraSide = firstPerson ? 0.5f : tpSide;
        foreach (var r in bodyRenderers)
            r.shadowCastingMode = firstPerson ? ShadowCastingMode.ShadowsOnly : ShadowCastingMode.On;
    }
}
