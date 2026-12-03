xof 0303txt 0032
template Vector {
 <3d82ab5e-62da-11cf-ab39-0020af71e433>
 FLOAT x;
 FLOAT y;
 FLOAT z;
}

template MeshFace {
 <3d82ab5f-62da-11cf-ab39-0020af71e433>
 DWORD nFaceVertexIndices;
 array DWORD faceVertexIndices[nFaceVertexIndices];
}

template Mesh {
 <3d82ab44-62da-11cf-ab39-0020af71e433>
 DWORD nVertices;
 array Vector vertices[nVertices];
 DWORD nFaces;
 array MeshFace faces[nFaces];
 [...]
}

template MeshNormals {
 <f6f23f43-7686-11cf-8f52-0040333594a3>
 DWORD nNormals;
 array Vector normals[nNormals];
 DWORD nFaceNormals;
 array MeshFace faceNormals[nFaceNormals];
}

template Coords2d {
 <f6f23f44-7686-11cf-8f52-0040333594a3>
 FLOAT u;
 FLOAT v;
}

template MeshTextureCoords {
 <f6f23f40-7686-11cf-8f52-0040333594a3>
 DWORD nTextureCoords;
 array Coords2d textureCoords[nTextureCoords];
}

template ColorRGBA {
 <35ff44e0-6c7c-11cf-8f52-0040333594a3>
 FLOAT red;
 FLOAT green;
 FLOAT blue;
 FLOAT alpha;
}

template ColorRGB {
 <d3e16e81-7835-11cf-8f52-0040333594a3>
 FLOAT red;
 FLOAT green;
 FLOAT blue;
}

template Material {
 <3d82ab4d-62da-11cf-ab39-0020af71e433>
 ColorRGBA faceColor;
 FLOAT power;
 ColorRGB specularColor;
 ColorRGB emissiveColor;
 [...]
}

template MeshMaterialList {
 <f6f23f42-7686-11cf-8f52-0040333594a3>
 DWORD nMaterials;
 DWORD nFaceIndexes;
 array DWORD faceIndexes[nFaceIndexes];
 [Material <3d82ab4d-62da-11cf-ab39-0020af71e433>]
}

template Frame {
 <3d82ab46-62da-11cf-ab39-0020af71e433>
 [...]
}

template Matrix4x4 {
 <f6f23f45-7686-11cf-8f52-0040333594a3>
 array FLOAT matrix[16];
}

template FrameTransformMatrix {
 <f6f23f41-7686-11cf-8f52-0040333594a3>
 Matrix4x4 frameMatrix;
}

Material TW_Mat {
 1.000000;1.000000;1.000000;1.000000;;
 9.999999;
 0.000000;0.000000;0.000000;;
 0.000000;0.000000;0.000000;;
}

Frame TWF_4_2 {

 FrameTransformMatrix {
  1.000000,0.000000,0.000000,0.000000,0.000000,1.000000,0.000000,0.000000,0.000000,0.000000,1.000000,0.000000,0.000000,0.000000,0.000000,1.000000;;
 }

 Mesh TWF_4_2 {
  18;
  0.209777;-0.095425;0.060000;,
  -0.104889;0.429253;0.060000;,
  -0.104889;-0.333828;0.060000;,
  0.209777;-0.095425;-0.060000;,
  -0.104889;0.429253;-0.060000;,
  -0.104889;-0.333828;-0.060000;,
  0.209777;-0.095425;0.060000;,
  -0.104889;0.429253;0.060000;,
  -0.104889;0.429253;-0.060000;,
  0.209777;-0.095425;-0.060000;,
  -0.104889;0.429253;0.060000;,
  -0.104889;-0.333828;0.060000;,
  -0.104889;-0.333828;-0.060000;,
  -0.104889;0.429253;-0.060000;,
  -0.104889;-0.333828;0.060000;,
  0.209777;-0.095425;0.060000;,
  0.209777;-0.095425;-0.060000;,
  -0.104889;-0.333828;-0.060000;;
  8;
  3;0,1,2;,
  3;3,5,4;,
  3;6,7,8;,
  3;6,8,9;,
  3;10,11,12;,
  3;10,12,13;,
  3;14,15,16;,
  3;14,16,17;;

  MeshNormals {
   18;
   0.000000;0.000000;1.000000;,
   0.000000;0.000000;1.000000;,
   0.000000;0.000000;1.000000;,
   0.000000;0.000000;-1.000000;,
   0.000000;0.000000;-1.000000;,
   0.000000;0.000000;-1.000000;,
   0.857594;0.514327;0.000000;,
   0.857594;0.514327;0.000000;,
   0.857594;0.514327;0.000000;,
   0.857594;0.514327;0.000000;,
   -1.000000;0.000000;0.000000;,
   -1.000000;0.000000;0.000000;,
   -1.000000;0.000000;0.000000;,
   -1.000000;0.000000;0.000000;,
   0.603890;-0.797067;0.000000;,
   0.603890;-0.797067;0.000000;,
   0.603890;-0.797067;0.000000;,
   0.603890;-0.797067;0.000000;;
   8;
   3;0,1,2;,
   3;3,5,4;,
   3;6,7,8;,
   3;6,8,9;,
   3;10,11,12;,
   3;10,12,13;,
   3;14,15,16;,
   3;14,16,17;;
  }

  MeshMaterialList {
   1;
   8;
   0,
   0,
   0,
   0,
   0,
   0,
   0,
   0;
   { TW_Mat }
  }

  MeshTextureCoords c1 {
   18;
   0.314666;0.862085;,
   0.000000;0.647886;,
   0.000000;0.959412;,
   0.314666;0.862085;,
   0.000000;0.647886;,
   0.000000;0.959412;,
   0.314666;0.862085;,
   0.000000;0.647886;,
   0.017152;0.643687;,
   0.331818;0.857885;,
   0.000000;0.647886;,
   0.000000;0.959412;,
   -0.020000;0.959412;,
   -0.020000;0.647886;,
   0.000000;0.959412;,
   0.314666;0.862085;,
   0.326743;0.868593;,
   0.012078;0.965920;;
  }
 }
}
