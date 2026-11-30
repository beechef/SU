Shader "SU/Cozy Ocean"
{
    Properties
    {
        [Header(Water Palette)]
        _Deep ("Deep Teal", Color) = (0.025,0.61,0.71,1)
        _Sea ("Turquoise", Color) = (0.035,0.80,0.83,1)
        _Cyan ("Bright Cyan", Color) = (0.06,0.88,0.91,1)
        _Aqua ("Pale Aqua", Color) = (0.32,0.94,0.91,1)
        _Overlap ("Overlap Teal", Color) = (0.03,0.73,0.81,1)
        [Header(Polygon Shapes)]
        _ShapeSize ("Polygon Size (metres)", Range(1,30)) = 8
        _Contrast ("Polygon Contrast", Range(0,1.5)) = 1
        _HorizonWash ("Distant Water Tint and Opacity", Color) = (0.84,0.75,0.91,0)
        _Drift ("Polygon Drift", Range(0,1)) = 0.18
        [Header(Waves)]
        _WaveIntensity ("Wave Intensity", Range(0,1)) = 0.55
        _WaveSpeed ("Wave Speed", Range(0,3)) = 0.45
        _WaveDirection ("Travel Direction (degrees X to Z)", Range(0,360)) = 80
        [NoScaleOffset] _WaveSprite1 ("Wave Variation 1", 2D) = "black" {}
        [NoScaleOffset] _WaveSprite2 ("Wave Variation 2", 2D) = "black" {}
        [NoScaleOffset] _WaveSprite3 ("Wave Variation 3", 2D) = "black" {}
        _WaveSizeMin ("Wave Size Min (metres)", Range(0.1,15)) = 2.5
        _WaveSizeMax ("Wave Size Max (metres)", Range(0.1,15)) = 5
        _Stroke ("Wave Stroke Opacity", Range(0,1)) = 0.72
        _StrokeColor ("Wave Stroke Color", Color) = (0.86,1,0.97,1)
        [Header(Contact Foam)]
        _TideHeight ("Water Level Amplitude (metres)", Range(0,0.6)) = 0.18
        _TidePeriod ("Rise and Fall Period (seconds)", Range(1,20)) = 5
        _FoamWidth ("Contact Width (metres of depth)", Range(0.005,0.5)) = 0.075
        _FoamColor ("Contact Color", Color) = (0.94,1,0.96,1)
        [Header(Sparkles)]
        _MinSize ("Sparkle Size Min (metres)", Range(0.015,0.3)) = 0.053
        _MaxSize ("Sparkle Size Max (metres)", Range(0.015,0.4)) = 0.12
        _SparkleColor ("Sparkle Color", Color) = (0.93,1,1,1)
        _Density ("Sparkle Density", Range(0,1)) = 0.47
        _Twinkle ("Twinkle Speed", Range(0,3)) = 0.72
        _Triangles ("Triangle Fraction", Range(0,1)) = 0.72
        [Header(Reflections)]
        _ReflectionStrength ("Reflection Strength", Range(0,1)) = 0.73
        _ReflectionTint ("Reflection Tint", Color) = (0.57,0.91,0.92,1)
        _Distortion ("Reflection Distortion", Range(0,0.02)) = 0.0017
    }
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" "Queue"="Transparent-20" "RenderType"="Transparent" }
        Pass
        {
            Tags { "LightMode"="SRPDefaultUnlit" }
            ZWrite Off
            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex Vert
            #pragma fragment Frag
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareDepthTexture.hlsl"
            CBUFFER_START(UnityPerMaterial)
            float4 _Deep, _Sea, _Cyan, _Aqua, _Overlap, _StrokeColor, _FoamColor, _SparkleColor, _ReflectionTint;
            float4 _HorizonWash;
            float _ShapeSize, _Contrast, _Drift, _WaveIntensity, _WaveSpeed, _Stroke, _FoamWidth;
            float _WaveDirection, _TideHeight, _TidePeriod;
            float _MinSize, _MaxSize, _Density, _Twinkle, _Triangles, _ReflectionStrength, _Distortion;
            float _WaveSizeMin, _WaveSizeMax;
            float4 _WaveSprite1_TexelSize, _WaveSprite2_TexelSize, _WaveSprite3_TexelSize;
            CBUFFER_END
            TEXTURE2D(_WaveSprite1); SAMPLER(sampler_WaveSprite1);
            TEXTURE2D(_WaveSprite2);
            TEXTURE2D(_WaveSprite3);
            TEXTURE2D(_OceanMirror); SAMPLER(sampler_OceanMirror);
            float4x4 _OceanMirrorVP;
            float _OceanMirrorReady;
            float _OceanTideOffset;
            struct Varyings { float4 clip : SV_POSITION; float3 world : TEXCOORD0; };
            Varyings Vert(float3 pos : POSITION)
            {
                Varyings o;
                o.world = TransformObjectToWorld(pos);
                float tide = sin(_Time.y * TWO_PI / max(1,_TidePeriod)) * _TideHeight * _WaveIntensity;
                o.world.y += lerp(tide,_OceanTideOffset,_OceanMirrorReady);
                o.clip = TransformWorldToHClip(o.world);
                return o;
            }
            float hash(float2 p)
            {
                float3 h = frac(p.xyx * float3(0.1031,0.1030,0.0973));
                h += dot(h,h.yzx + 33.33);
                return frac((h.x + h.y)*h.z);
            }
            float inside(float distanceToEdge, float aa)
            {
                return saturate(0.5 - distanceToEdge / max(aa,0.00001));
            }
            // Stagger rows and shear each cutout. The two ends can taper independently.
            float facet(float2 p, float seed)
            {
                p.x += hash(float2(floor(p.y),seed)) * 3.0;
                float2 id = floor(p) + seed;
                float2 q = frac(p)-0.5;
                float u = q.x / lerp(0.28,0.49,hash(id));
                float a = hash(id+1.3), b = hash(id+5.7);
                float span = lerp(a < 0.35 ? 0.0 : 0.17+a*0.20,0.08+b*0.27,saturate(u*0.5+0.5));
                float d = max((abs(u)-1)*0.35, abs(q.y - u*(a-b)*0.11) - span);
                return inside(d, min(0.09,fwidth(d)));
            }
            float wave(float2 world, float t)
            {
                float angle = radians(_WaveDirection);
                float2 travel = float2(cos(angle),sin(angle));
                float2 across = float2(travel.y,-travel.x);
                float2 metres = float2(dot(world,across),dot(world,travel)-t*0.95);
                float maxWidth = max(0.1,max(_WaveSizeMin,_WaveSizeMax));
                float2 cell = float2(max(4.8,maxWidth*1.15),max(2.2,maxWidth*0.42));
                float2 grid = metres/cell;
                float fade = 1-smoothstep(0.08,0.45,max(fwidth(grid.x),fwidth(grid.y)));
                grid.x += hash(float2(floor(grid.y),82));
                float2 id = floor(grid);
                float2 offset = frac(grid)-0.5;
                offset.y -= 0.20*(hash(id+17.2)-0.5);
                float width = lerp(min(_WaveSizeMin,_WaveSizeMax),maxWidth,hash(id+7.4));
                uint variation = (uint)(3*hash(id+25.3));
                float2 pixels = variation == 0 ? _WaveSprite1_TexelSize.zw :
                                variation == 1 ? _WaveSprite2_TexelSize.zw : _WaveSprite3_TexelSize.zw;
                float2 size = max(width,0.1)*float2(1,pixels.y/max(1,pixels.x));
                float2 uv = 0.5 + offset*cell/size;
                // Different tiles may use different sprites. Derive the footprint before tiling.
                float2 dx = ddx(metres)/size, dy = ddy(metres)/size;
                float mask;
                if (variation == 0)
                    mask = SAMPLE_TEXTURE2D_GRAD(_WaveSprite1,sampler_WaveSprite1,uv,dx,dy).a;
                else if (variation == 1)
                    mask = SAMPLE_TEXTURE2D_GRAD(_WaveSprite2,sampler_WaveSprite1,uv,dx,dy).a;
                else
                    mask = SAMPLE_TEXTURE2D_GRAD(_WaveSprite3,sampler_WaveSprite1,uv,dx,dy).a;
                float pulse = smoothstep(-0.65,0.35,sin(t+hash(id)*TWO_PI));
                return mask*all(uv == saturate(uv))*fade*pulse*step(0.48,hash(id+9.8));
            }
            float spark(float2 d, float r, float isTriangle)
            {
                float2 q = d/max(r,0.001);
                float edge = isTriangle > 0.5 ? max(q.y-0.58, abs(q.x)*1.6-q.y-0.85)
                                           : abs(q.x)*1.32+abs(q.y)-1;
                return inside(edge,1.4/max(r,0.001))*smoothstep(0.8,2.3,r);
            }
            float glints(Varyings i)
            {
                // Measure the glyph in pixels around a world-space anchor to preserve its silhouette.
                const float spacing = 3.1;
                float2 grid = i.world.xz/spacing;
                grid.x += hash(float2(floor(grid.y),14));
                float2 id = floor(grid);
                float2 offset = frac(grid) - lerp(0.34,0.66,float2(hash(id+11),hash(id+7)));
                float3 anchor = i.world - float3(offset.x,0,offset.y)*spacing;
                float4 clip = TransformWorldToHClip(anchor);
                float2 center = ComputeScreenPos(clip).xy/max(clip.w,0.001)*_ScaledScreenParams.xy;
                float2 delta = i.clip.xy-center;
                delta.y *= _ProjectionParams.x;
                #if UNITY_UV_STARTS_AT_TOP
                delta.y *= -1;
                #endif
                float metres = lerp(min(_MinSize,_MaxSize),max(_MinSize,_MaxSize),hash(id+31));
                float r = metres*abs(UNITY_MATRIX_P._m11)*_ScaledScreenParams.y/(2*max(clip.w,0.001));
                float tri = step(hash(id+8),_Triangles);
                float g = spark(delta,r,tri);
                float group = hash(id+22);
                if (tri > 0.5 && group > 0.4) g = max(g,spark(delta-float2(2.25,-0.45)*r,r*0.70,1));
                if (tri > 0.5 && group > 0.83) g = max(g,spark(delta-float2(-1.9,0.65)*r,r*0.52,1));
                float envelope = smoothstep(-0.72,0.5,cos(_Time.y*_Twinkle+hash(id+19)*6.283));
                return g*envelope*step(hash(id+44),_Density)*smoothstep(0.0,0.14,0.5-max(abs(frac(grid).x-0.5),abs(frac(grid).y-0.5)));
            }
            half4 Frag(Varyings i) : SV_Target
            {
                float2 p = i.world.xz;
                float2 q = p/max(_ShapeSize,0.01);
                float drift = _Time.y*_Drift*0.019;
                float a = facet(float2(q.x*0.61+q.y*0.27,q.y*1.04-q.x*0.24)+float2(drift,0.2*drift),2);
                float b = facet(float2(q.x*0.44-q.y*0.4,q.y*1.35+q.x*0.37)+float2(2.3-drift*0.61,0.9+drift*0.3),17);
                float c = facet(float2(q.x*0.58+q.y*0.18,q.y*2.1-q.x*0.29)+float2(-0.6,drift*0.75),41);
                float3 col = lerp(_Sea.rgb,_Deep.rgb,a);
                col = lerp(col,lerp(_Cyan.rgb,_Overlap.rgb,a),b);
                col = lerp(col,lerp(_Aqua.rgb,_Cyan.rgb,max(a,b)),c*0.84);
                float footprint = max(fwidth(q.x),fwidth(q.y));
                float farContrast = 1-smoothstep(0.08,0.85,footprint);
                col = max(0,_Sea.rgb+(col-_Sea.rgb)*_Contrast*farContrast);
                float t = _Time.y*_WaveSpeed*_WaveIntensity;
                float4 mirror = mul(_OceanMirrorVP,float4(i.world,1));
                float2 uv = mirror.xy/max(mirror.w,0.001)*0.5+0.5;
                uv += float2(sin(p.y*2.2+t)+0.35*sin(p.x+t),cos(p.x*1.3+t)*0.38)*_Distortion*_WaveIntensity;
                float3 reflected = SAMPLE_TEXTURE2D(_OceanMirror,sampler_OceanMirror,saturate(uv)).rgb;
                reflected = max(0, lerp(dot(reflected,float3(0.2126,0.7152,0.0722)).xxx,reflected,1.16));
                float coverage = smoothstep(0.0001,0.006,max(reflected.r,max(reflected.g,reflected.b)));
                col = lerp(col,reflected*lerp(float3(1,1,1),_ReflectionTint.rgb,0.55),_OceanMirrorReady*_ReflectionStrength*coverage);
                col = lerp(col,_StrokeColor.rgb,wave(p,t)*_Stroke*_WaveIntensity);
                float2 screenUV = GetNormalizedScreenSpaceUV(i.clip);
                float depth = SampleSceneDepth(screenUV);
                #if !UNITY_REVERSED_Z
                depth = lerp(UNITY_NEAR_CLIP_VALUE,1,depth);
                #endif
                float3 scene = ComputeWorldSpacePosition(screenUV,depth,UNITY_MATRIX_I_VP);
                float gap = i.world.y-scene.y;
                float width = _FoamWidth*(1+0.16*_WaveIntensity*sin(p.x*5+p.y*3+t));
                float foam = inside(gap-width,min(width*0.6,fwidth(gap)))*step(-0.002,gap);
                col = lerp(col,_FoamColor.rgb,foam*_FoamColor.a);
                col = lerp(col,_SparkleColor.rgb,glints(i)*_SparkleColor.a);
                float distanceFade = smoothstep(12,100,length(i.world.xz-_WorldSpaceCameraPos.xz));
                col = lerp(col,_HorizonWash.rgb,distanceFade*_HorizonWash.a);
                return half4(col,1);
            }
            ENDHLSL
        }
    }
}




