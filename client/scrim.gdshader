shader_type canvas_item;
uniform bool mobile;
uniform bool hud;
uniform bool panel;
void fragment(){
    float opacity=mix(.82,.22,smoothstep(0.,.48,UV.x))*(1.-smoothstep(.48,1.,UV.x));
    if(panel) opacity=max(opacity,.95*(1.-smoothstep(.32,.44,UV.x)));
    if(mobile) opacity=.89*smoothstep(.55,1.,UV.y)+.4*(1.-smoothstep(.0,.25,UV.y));
    if(hud){
        float left=distance(UV,vec2(.107,mobile?.17:.85));
        float right=distance(UV,vec2(.89,mobile?.17:.84));
        opacity=.75*(1.-smoothstep(.06,.22,min(left,right)));
    }
    if (!mobile) opacity=max(opacity,.63*smoothstep(.86,1.,UV.y));
    COLOR=vec4(.02745,.03137,.03921,opacity);
}
