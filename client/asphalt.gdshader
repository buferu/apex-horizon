shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D diffuse_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wetness : hint_range(0,1);
uniform vec3 vehicle;
uniform bool verge = false;
uniform bool runway = false;
varying vec3 world;
void vertex(){
    world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
    vec2 uv=world.xz*.19;
    vec3 asphalt=texture(diffuse_map,uv).rgb;
    float macro=texture(rough_map,uv*.137).r;
    float water=wetness*smoothstep(.35,.68,macro);
    float line=0.;
    if (runway) {
        float edge=min(UV.x,1.-UV.x)*UV2.x;
        float lane=abs(fract(UV.x*UV2.y+.5)-.5)*UV2.x/UV2.y;
        float dash=step(.51,fract(UV.y*.10));
        float aa=clamp(fwidth(edge),.01,.35);
        line=max(1.-smoothstep(.065,.065+aa,abs(edge-.30)),(1.-smoothstep(.055,.055+aa,lane))*dash*step(.5,edge));
        line*=smoothstep(.22,.6,texture(rough_map,uv*2.).r);
    }
    ALBEDO=mix(asphalt*.54,vec3(.88,.85,.76),line)*(1.-.52*wetness);
    if (verge) ALBEDO=mix(vec3(.045,.054,.028),vec3(.135,.138,.082),macro)*(.5+asphalt.g*4.);
    ROUGHNESS=mix(texture(rough_map,uv).r,.075,water);
    SPECULAR=.24+.17*wetness;
    NORMAL = normalize((VIEW_MATRIX * vec4(0.,1.,0.,0.)).xyz);
    TANGENT = normalize((VIEW_MATRIX * vec4(1.,0.,0.,0.)).xyz);
    BINORMAL = normalize((VIEW_MATRIX * vec4(0.,0.,1.,0.)).xyz);
    NORMAL_MAP=texture(normal_map,uv).rgb;
    vec2 local=world.xz-vehicle.xy;
    float c=cos(vehicle.z), s=sin(vehicle.z);
    local=vec2(dot(local,vec2(c,-s)),dot(local,vec2(s,c)));
    float contact=1.-smoothstep(.76,1.48,length(local/vec2(1.17,2.77)));
    float tires=1.-smoothstep(.12,.47,length(abs(local)-vec2(.76,1.37)));
    float shade=1.-max(contact*.88,tires*.99);
    ALBEDO*=shade;
    SPECULAR*=shade;
    AO=shade;
    NORMAL_MAP_DEPTH=.65*(1.-water*.95);
}
