//
//  texture_helper.m
//  IntroOpenGL
//
//  Created by Ilya Rimchikov on 11/03/14.
//  Copyright (c) 2014 Learn OpenGL ES. All rights reserved.
//

#include "texture_helper.h"

static void texture_replace_white_background(GLubyte *data, size_t pixelCount, CGFloat red, CGFloat green, CGFloat blue)
{
    CGFloat darkest = 1.0f;
    for (size_t i = 0; i < pixelCount; i++)
    {
        GLubyte *pixel = data + i * 4;
        if (pixel[3] != 255)
            continue;
        GLubyte lowest = MIN(pixel[0], MIN(pixel[1], pixel[2]));
        darkest = MIN(darkest, lowest / 255.0f);
    }
    
    CGFloat target[3] = {red, green, blue};
    for (size_t i = 0; i < pixelCount; i++)
    {
        GLubyte *pixel = data + i * 4;
        if (pixel[3] == 0)
            continue;
        
        CGFloat alpha = pixel[3] / 255.0f;
        CGFloat components[3];
        for (int c = 0; c < 3; c++)
            components[c] = MIN(1.0f, pixel[c] / 255.0f / alpha);
        
        CGFloat lowest = MIN(components[0], MIN(components[1], components[2]));
        CGFloat weight = darkest > 0.99f ? 1.0f : MAX(0.0f, MIN(1.0f, (lowest - darkest) / (1.0f - darkest)));
        for (int c = 0; c < 3; c++)
        {
            CGFloat value = components[c] - weight * (1.0f - target[c]);
            pixel[c] = (GLubyte)(MAX(0.0f, MIN(1.0f, value)) * alpha * 255.0f + 0.5f);
        }
    }
}

static GLuint texture_create(NSString *fileName, bool replaceBackground, CGFloat red, CGFloat green, CGFloat blue)
{

    CGImageRef spriteImage = [[UIImage imageNamed:fileName] CGImage];
    if (!spriteImage) {
        NSLog(@"Failed to load image %@", fileName);
        exit(1);
    }

    
    // 2
    size_t width = CGImageGetWidth(spriteImage);
    size_t height = CGImageGetHeight(spriteImage);
    
    GLubyte * spriteData = (GLubyte *) calloc(width*height*4, sizeof(GLubyte));
    
    CGContextRef spriteContext = CGBitmapContextCreate(spriteData, width, height, 8, width*4, CGImageGetColorSpace(spriteImage), (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    
    // 3
    CGContextDrawImage(spriteContext, CGRectMake(0, 0, width, height), spriteImage);
    
    CGContextRelease(spriteContext);
    
    if (replaceBackground)
        texture_replace_white_background(spriteData, width * height, red, green, blue);
    
    // 4
    GLuint texName;
    
    glGenTextures(1, &texName);
    glBindTexture(GL_TEXTURE_2D, texName);
    
    
    // use linear filetring
    glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAG_FILTER,GL_LINEAR);
    // clamp to edge
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    
    
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, (GLsizei)width, (GLsizei)height, 0, GL_RGBA, GL_UNSIGNED_BYTE, spriteData);
    
    free(spriteData);
    return texName;
}

GLuint setup_texture(NSString *fileName)
{
    return texture_create(fileName, false, 1.0f, 1.0f, 1.0f);
}

GLuint setup_texture_on_background(NSString *fileName, CGFloat red, CGFloat green, CGFloat blue)
{
    return texture_create(fileName, true, red, green, blue);
}



