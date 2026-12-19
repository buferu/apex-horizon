shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform vec3 pigment : source_color = vec3(0.77,0.11,0.04);
uniform float gloss : hint_range(0,1) = 0.94;
uniform float wetness : hint_range(0,1);
varying vec3 local;
void vertex() {
    local=VERTEX;
}
float grain(vec3 p){
    vec3 q=fract(p*vec3(.1031,.1030,.0973));
    q+=dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
void fragment(){
    if(!FRONT_FACING) NORMAL=-NORMAL;
    float facing=clamp(dot(NORMAL,VIEW),0.,1.);
    float edge=pow(1.-facing,5.);
    float flakes=(grain(floor(local*1160.))-.5)*max(0.,1.-length(fwidth(local))*80.);
    vec2 bead=fract(local.xz*145.)-.5;
    float drops=wetness*(1.-smoothstep(.06,.19,length(bead)))*step(.72,grain(floor(local*145.)));
    ALBEDO=pigment*(.76+edge*.4+flakes*.17);
    METALLIC=.64;
    ROUGHNESS=clamp(.39-gloss*.22+flakes*.1-drops*.12,.07,.8);
    CLEARCOAT=.95;
    CLEARCOAT_ROUGHNESS=.22-.15*gloss;
    SPECULAR=.5;
}
