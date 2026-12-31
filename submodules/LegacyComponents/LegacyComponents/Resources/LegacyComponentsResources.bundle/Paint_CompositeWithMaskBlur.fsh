precision highp float;

varying vec2 varTexcoord;

uniform sampler2D texture;
uniform sampler2D mask;
uniform sampler2D blurred;

void main (void)
{
    vec4 dst = texture2D(texture, varTexcoord.st, 0.0);
    vec4 color = texture2D(blurred, varTexcoord.st, 0.0);
    float srcAlpha = color.a * texture2D(mask, varTexcoord.st, 0.0).a;
    
    float outAlpha = srcAlpha + dst.a * (1.0 - srcAlpha);
    
    gl_FragColor.rgb = outAlpha > 0.0 ? (color.rgb * srcAlpha + dst.rgb * dst.a * (1.0 - srcAlpha)) / outAlpha : vec3(0.0);
    gl_FragColor.a = outAlpha;
}
