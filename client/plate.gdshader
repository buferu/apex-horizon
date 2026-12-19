shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D stamp : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 center;
uniform float sign_x;
uniform float aspect;
uniform bool metallic_finish;
varying vec2 face;
void vertex(){
    vec3 local=VERTEX-center;
    face=vec2(.5+sign_x*local.x/.32,.5-local.y/.11);
    VERTEX.x=local.x*(aspect>3.?1.62:1.04);
    VERTEX.y=center.y+local.y*(aspect>3.?1.:1.49);
}
void fragment(){
    vec2 uv=clamp(face,vec2(.001),vec2(.999));
    vec4 stamp_data=texture(stamp,uv);
    vec2 dx=vec2(.0026,0.);
    vec2 dy=vec2(0.,.0052);
    vec2 bevel=vec2(texture(stamp,uv-dx).a-texture(stamp,uv+dx).a,
                    texture(stamp,uv+dy).a-texture(stamp,uv-dy).a);
    vec3 right=normalize((VIEW_MATRIX*MODEL_MATRIX*vec4(sign_x,0.,0.,0.)).xyz);
    vec3 up=normalize((VIEW_MATRIX*MODEL_MATRIX*vec4(0.,1.,0.,0.)).xyz);
    NORMAL=normalize(NORMAL+.65*(right*bevel.x+up*bevel.y));
    ALBEDO=stamp_data.rgb;
    ROUGHNESS=mix(.43,.21,stamp_data.a);
    METALLIC=metallic_finish?.63:.18;
    EMISSION=stamp_data.rgb*.09;
}
