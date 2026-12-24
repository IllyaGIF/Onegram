#ifndef COMMMON_H
#define COMMMON_H

#ifdef GLES
#    define noperspective
// GLSL ES 1.00 has no flat qualifier. The values that the shaders pass flat
// are the same at every vertex of a primitive, so plain interpolation keeps them.
#    define flat
#endif



#endif
