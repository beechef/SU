Shader "SU/Cozy Coast Sky"
{
    Properties
    {
        [Header(Sky Gradient)]
        _Horizon ("Horizon Color", Color) = (0.79,0.97,0.89,1)
        _Mid ("Mid Sky Color", Color) = (0.55,0.87,0.91,1)
        _Zenith ("Zenith Color", Color) = (0.44,0.68,0.89,1)
        _Lower ("Lower Sky Color", Color) = (0.52,0.84,0.85,1)
        _MidHeight ("Mid Color Height", Range(0.06,0.85)) = 0.19
        _MintWidth ("Horizon Transition Width", Range(0.02,0.45)) = 0.14
        _SkyIntensity ("Sky Intensity", Range(0,4)) = 1
        _Saturation ("Saturation", Range(0,2)) = 1
        [Header(Sun Bands)]
        [Toggle] _Bands ("Enable Sun Bands", Float) = 1
        [HDR] _BandTint ("Band Tint", Color) = (0.79,1,0.98,1)
        _BandWidth ("Band Width", Range(0.2,2.2)) = 1
        _BandAngle ("Band Angle (degrees)", Range(-90,90)) = 23
        _BandOpacity ("Band Opacity", Range(0,1)) = 0.44
        _BandEmission ("Band Emission", Range(0,6)) = 1.06
        _Shimmer ("Shimmer Amount", Range(0,0.5)) = 0.035
        _ShimmerSpeed ("Shimmer Speed", Range(0,3)) = 0.38
        _SunRadius ("Sun Radius (degrees)", Range(0,6)) = 0
        [HDR] _SunColor ("Sun Glow", Color) = (1,0.88,0.77,1)
        [Header(Stars)]
        _StarDensity ("Star Density", Range(0,1)) = 0.19
        _StarMin ("Star Size Min (degrees)", Range(0.02,0.9)) = 0.13
        _StarMax ("Star Size Max (degrees)", Range(0.02,0.9)) = 0.78
        _StarThickness ("Star Thickness", Range(0.15,1)) = 0.64
        [HDR] _StarColor ("Star Color", Color) = (1,0.985,0.92,1)
        _StarEmission ("Star Emission", Range(0,10)) = 2.7
        _TwinkleAmount ("Twinkle Amount", Range(0,1)) = 0.24
        _TwinkleSpeed ("Twinkle Speed", Range(0,4)) = 0.72
    }
    SubShader
    {
        Tags { "Queue"="Background" "RenderType"="Background" "PreviewType"="Skybox" "RenderPipeline"="UniversalPipeline" }
        Cull Off ZWrite Off
        Pass
        {
            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex Vert
            #pragma fragment Frag
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            CBUFFER_START(UnityPerMaterial)
            float4 _Horizon, _Mid, _Zenith, _Lower, _BandTint, _StarColor;
            float _MidHeight, _MintWidth, _SkyIntensity, _Saturation;
            float _Bands, _BandWidth, _BandAngle, _BandOpacity, _BandEmission, _Shimmer, _ShimmerSpeed;
            float4 _SunColor;
            float _SunRadius;
            float _StarDensity, _StarMin, _StarMax, _StarThickness, _StarEmission, _TwinkleAmount, _TwinkleSpeed;
            CBUFFER_END
            struct Varyings { float4 position : SV_POSITION; float3 ray : TEXCOORD0; };
            Varyings Vert(float3 p : POSITION)
            {
                Varyings o;
                o.position = TransformObjectToHClip(p);
                o.ray = p;
                return o;
            }

            float3 skyGradient(float h)
            {
                float mid = _MidHeight;
                // Shift the midpoint of the mint-to-cyan blend while retaining the mid-colour stop.
                float u = saturate(h/mid);
                float bias = _MintWidth / 0.14;
                u = u / max(0.001, u + (1-u)*bias);
                float3 upper = lerp(_Horizon.rgb,_Mid.rgb,smoothstep(0,1,u));
                upper = lerp(upper,_Zenith.rgb,smoothstep(0,1,saturate((h-mid)/(1-mid))*2.2));
                float3 color = lerp(upper,_Lower.rgb,smoothstep(0,_MintWidth+0.15,-h));
                return lerp(dot(color,float3(0.2126,0.7152,0.0722)).xxx,color,_Saturation)*_SkyIntensity;
            }

            float band(float crossTrack, float along, float center, float halfWidth, float phase)
            {
                float width = halfWidth*_BandWidth*(1+0.27*sin(2.7*along+phase));
                float offset = crossTrack-center-0.018*sin(along*3+phase);
                float aa = max(0.0001,fwidth(offset));
                float mask = smoothstep(-width-aa,-0.87*width+aa,offset)
                           * (1-smoothstep(width*0.36-aa,width+aa,offset));
                return mask*(1+_Shimmer*sin(_Time.y*_ShimmerSpeed+phase));
            }

            float hash(float2 id)
            {
                float3 p = frac(id.xyx*float3(0.1031,0.1030,0.0973));
                p += dot(p,p.yzx+33.33);
                return frac((p.x+p.y)*p.z);
            }
            float stars(float3 dir, float pixelAngle)
            {
                // Equal angular spacing along latitude rings. Modulo longitude closes every ring.
                const float stepLat = PI/40;
                float lat = asin(clamp(dir.y,-1,1));
                float row = clamp(floor((lat+HALF_PI)/stepLat),0,39);
                float ringLat = (row+0.5)*stepLat-HALF_PI;
                float count = max(1,floor(TWO_PI*cos(ringLat)/stepLat+0.5));
                float turn = atan2(dir.z,dir.x+1e-9)/TWO_PI;
                float shift = hash(float2(row,79));
                float cell = floor(frac(turn+shift)*count);
                float2 id = float2(cell,row);
                float longitude = TWO_PI*((cell+0.28+0.44*hash(id+11))/count-shift);
                float latitude = ringLat+(hash(id+9)-0.5)*0.42*stepLat;
                float sl,cl,st,ct;
                sincos(longitude,sl,cl);
                sincos(latitude,st,ct);
                float3 right = float3(-sl,0,cl);
                float3 up = float3(-st*cl,ct,-st*sl);
                float size = pow(hash(id+17),3.4);
                float r = 0.5*radians(lerp(min(_StarMin,_StarMax),max(_StarMin,_StarMax),size));
                float2 local = abs(float2(dot(dir,right),dot(dir,up)));
                float edge = local.x/_StarThickness+local.y-r;
                float aa = pixelAngle*sqrt(1+rcp(_StarThickness*_StarThickness));
                float shape = saturate(0.5-edge/aa)*smoothstep(0.4,1.35,2*r/pixelAngle);
                float pulse = 1-_TwinkleAmount*(0.5+0.5*sin(_Time.y*_TwinkleSpeed+TWO_PI*hash(id+56)));
                return shape*pulse*(hash(id+77)<_StarDensity)*smoothstep(-0.01,0.055,dir.y);
            }

            float4 Frag(Varyings i) : SV_Target
            {
                float3 dir = normalize(i.ray);
                float3 color = skyGradient(dir.y);
                if (_Bands > 0.5)
                {
                    float s,c;
                    sincos(radians(_BandAngle),s,c);
                    float crossTrack = dot(dir.xy,float2(-s,c));
                    float along = dot(dir.xy,float2(c,s))+0.3*dir.z;
                    float bands = band(crossTrack,along,-0.21,0.045,1.6)
                                + band(crossTrack,along,-0.112,0.012,3.1)
                                + band(crossTrack,along,0.071,0.036,0.3)
                                + band(crossTrack,along,0.205,0.019,4.8)
                                + band(crossTrack,along,0.285,0.061,2.4)
                                + band(crossTrack,along,0.59,0.052,5.7);
                    float blend = saturate(bands*_BandOpacity*smoothstep(-0.055,0.15,dir.y));
                    color = lerp(color,_BandTint.rgb*_BandEmission,blend);
                }
                float pixelAngle = max(1e-6,max(length(ddx(dir)),length(ddy(dir))));
                float star = stars(dir,pixelAngle);
                if (_SunRadius > 0 && dot(_MainLightPosition.xyz,_MainLightPosition.xyz) > 0.5)
                {
                    float radius = radians(_SunRadius);
                    float distanceToSun = length(dir-normalize(_MainLightPosition.xyz));
                    float disc = 1-smoothstep(radius-pixelAngle,radius+pixelAngle,distanceToSun);
                    float halo = exp2(-distanceToSun*distanceToSun/(radius*radius*5));
                    color = lerp(color, _SunColor.rgb, 0.32*halo);
                    color = lerp(color, _SunColor.rgb, disc);
                }
                return float4(lerp(max(0,color),_StarColor.rgb*_StarEmission,star),1);
            }
            ENDHLSL
        }
    }
    Fallback Off
}
