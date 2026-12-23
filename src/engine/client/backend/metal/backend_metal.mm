#include <base/detect.h>

#if defined(CONF_BACKEND_METAL) && defined(CONF_PLATFORM_IOS)

#include "backend_metal.h"

#include <base/dbg.h>
#include <base/log.h>
#include <base/math.h>
#include <base/mem.h>
#include <base/str.h>

#include <engine/client/backend_sdl.h>
#include <engine/gfx/image_manipulation.h>
#include <engine/graphics.h>
#include <engine/shared/config.h>

#include <game/client/components/bestclient/motion_blur.h>

#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#import <UIKit/UIKit.h>
#include <OpenGLES/ES3/gl.h>

#include <SDL.h>
#include <SDL_syswm.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <vector>
#include <cstdarg>
#include <cstdio>
#include <dispatch/dispatch.h>

static char g_aMetalLastError[512] = {0};

static void MetalSetError(const char *pFormat, ...)
{
	va_list Args;
	va_start(Args, pFormat);
	vsnprintf(g_aMetalLastError, sizeof(g_aMetalLastError), pFormat, Args);
	va_end(Args);
	log_error("gfx/metal", "%s", g_aMetalLastError);
}

@interface BcMetalView : UIView
@end

@implementation BcMetalView

+ (Class)layerClass
{
	return [CAMetalLayer class];
}

@end

static CGFloat MetalScaleForView(UIView *pView)
{
	CGFloat Scale = 0.0;
	if(pView != nil && pView.window != nil && pView.window.screen != nil)
		Scale = pView.window.screen.scale;
	if(Scale <= 0.0 && pView != nil)
		Scale = pView.contentScaleFactor;
	if(Scale <= 0.0)
		Scale = [UIScreen mainScreen].scale;
	if(Scale <= 0.0)
		Scale = 1.0;
	return Scale;
}

namespace
{
	enum EProgram
	{
		P_PRIM_COLOR = 0,
		P_PRIM_TEX,
		P_TEXT,
		P_SPRITE,
		P_TILE_COLOR,
		P_TILE_TEX,
		P_QUAD_COLOR,
		P_QUAD_TEX,
		P_TEX3D_COLOR,
		P_TEX3D_TEX,
		P_CLEAR,
		P_PRESENT,
		P_BLUR,
		P_COUNT,
	};

	static const char *const s_apVertexFunctions[P_COUNT] = {
		"prim_vertex",
		"prim_vertex",
		"prim_vertex",
		"sprite_vertex",
		"tile_vertex_plain",
		"tile_vertex_tex",
		"quad_vertex",
		"quad_vertex",
		"tex3d_vertex",
		"tex3d_vertex",
		"fullscreen_vertex",
		"fullscreen_vertex",
		"fullscreen_vertex",
	};

	static const char *const s_apFragmentFunctions[P_COUNT] = {
		"prim_frag_color",
		"prim_frag_tex",
		"text_frag",
		"sprite_frag",
		"tile_frag_color",
		"tile_frag_tex",
		"quad_frag_color",
		"quad_frag_tex",
		"tex3d_frag_color",
		"tex3d_frag_tex",
		"clear_frag",
		"present_frag",
		"blur_frag",
	};

	enum EVertexLayout
	{
		LAYOUT_NONE = 0,
		LAYOUT_SVERTEX,
		LAYOUT_TILE_PLAIN,
		LAYOUT_TILE_TEX,
		LAYOUT_QUAD,
		LAYOUT_TEX3D,
	};

	static const int s_aVertexLayouts[P_COUNT] = {
		LAYOUT_SVERTEX,
		LAYOUT_SVERTEX,
		LAYOUT_SVERTEX,
		LAYOUT_SVERTEX,
		LAYOUT_TILE_PLAIN,
		LAYOUT_TILE_TEX,
		LAYOUT_QUAD,
		LAYOUT_QUAD,
		LAYOUT_TEX3D,
		LAYOUT_TEX3D,
		LAYOUT_NONE,
		LAYOUT_NONE,
		LAYOUT_NONE,
	};

	// Uniform block shared by all vertex/fragment shaders. Every field is a vec4 so
	// that the C++ and MSL layouts are identical without any padding differences.
	struct MetalUniforms
	{
		float m_aPos0[4];
		float m_aPos1[4];
		float m_aColor[4];
		float m_aVertexColor[4];
		float m_aTextColor[4];
		float m_aOutlineColor[4];
		float m_aExtra[4]; // x = center.x, y = center.y, z = rotation, w = textureSize
		float m_aExtra2[4]; // x = offset.x, y = offset.y, z = scale.x, w = scale.y
		float m_aMeta[4]; // x = quad base index, y = grouped, z = border
	};

	static const char *const s_pMetalShaderSource = R"MSL(
#include <metal_stdlib>
using namespace metal;

struct Uniforms
{
	float4 pos0;
	float4 pos1;
	float4 color;
	float4 vertexColor;
	float4 textColor;
	float4 outlineColor;
	float4 extra;
	float4 extra2;
	float4 meta;
};

struct PrimIn
{
	float2 pos [[attribute(0)]];
	float2 uv [[attribute(1)]];
	float4 color [[attribute(2)]];
};

struct PrimOut
{
	float4 position [[position]];
	float2 uv;
	float4 color;
};

static float2 RotateAround(float2 Point, float2 Center, float Rotation)
{
	float X = Point.x - Center.x;
	float Y = Point.y - Center.y;
	float C = cos(Rotation);
	float S = sin(Rotation);
	return float2(X * C - Y * S + Center.x, X * S + Y * C + Center.y);
}

static float2 ProjectPoint(Uniforms u, float2 Point)
{
	float4 P = float4(Point, 0.0f, 1.0f);
	return float2(dot(u.pos0, P), dot(u.pos1, P));
}

vertex PrimOut prim_vertex(PrimIn in [[stage_in]], constant Uniforms &u [[buffer(1)]])
{
	float2 Point = in.pos;
	if(u.extra.z != 0.0f)
	{
		Point = RotateAround(Point, u.extra.xy, u.extra.z);
	}

	PrimOut Out;
	Out.position = float4(ProjectPoint(u, Point), 0.0f, 1.0f);
	float TextureSize = max(u.extra.w, 0.0001f);
	Out.uv = in.uv / TextureSize;
	Out.color = in.color;
	return Out;
}

fragment float4 prim_frag_color(PrimOut in [[stage_in]], constant Uniforms &u [[buffer(0)]])
{
	return in.color * u.vertexColor;
}

fragment float4 prim_frag_tex(PrimOut in [[stage_in]], constant Uniforms &u [[buffer(0)]], texture2d<float> tex [[texture(0)]], sampler smp [[sampler(0)]])
{
	return tex.sample(smp, in.uv) * in.color * u.vertexColor;
}

fragment float4 text_frag(PrimOut in [[stage_in]], constant Uniforms &u [[buffer(0)]], texture2d<float> textTex [[texture(0)]], texture2d<float> outlineTex [[texture(1)]], sampler smp [[sampler(0)]])
{
	float4 textColor = u.textColor * in.color * float4(1.0f, 1.0f, 1.0f, textTex.sample(smp, in.uv).r);
	float4 textOutlineTex = u.outlineColor * float4(1.0f, 1.0f, 1.0f, outlineTex.sample(smp, in.uv).r);

	float OutlineBlend = 1.0f - textColor.a;
	float4 textOutlineFrag = float4(textOutlineTex.rgb * textOutlineTex.a, textOutlineTex.a) * OutlineBlend;
	float3 textFrag = textColor.rgb * textColor.a;
	float3 finalFragColor = textOutlineFrag.rgb + textFrag;
	float RealAlpha = textOutlineFrag.a + textColor.a;
	if(RealAlpha > 0.0f)
	{
		return float4(finalFragColor / RealAlpha, RealAlpha);
	}
	return float4(0.0f, 0.0f, 0.0f, 0.0f);
}

struct SpriteOut
{
	float4 position [[position]];
	float2 uv;
	float4 color;
};

vertex SpriteOut sprite_vertex(PrimIn in [[stage_in]], constant Uniforms &u [[buffer(1)]], const device float4 *rsp [[buffer(2)]], uint instanceId [[instance_id]])
{
	float4 RSP = rsp[instanceId];
			float2 Point = in.pos;
	if(RSP.w != 0.0f)
	{
		Point = RotateAround(Point, u.extra.xy, RSP.w);
	}
	Point *= RSP.z;
	Point += RSP.xy;

	SpriteOut Out;
	Out.position = float4(ProjectPoint(u, Point), 0.0f, 1.0f);
	Out.uv = in.uv;
	Out.color = in.color;
	return Out;
}

fragment float4 sprite_frag(SpriteOut in [[stage_in]], constant Uniforms &u [[buffer(0)]], texture2d<float> tex [[texture(0)]], sampler smp [[sampler(0)]])
{
	return tex.sample(smp, in.uv) * in.color * u.vertexColor;
}

struct TileInPlain
{
	float2 pos [[attribute(0)]];
};

struct TileIn
{
	float2 pos [[attribute(0)]];
	uchar4 tex [[attribute(1)]];
};

struct TileOut
{
	float4 position [[position]];
	float3 uv;
};

vertex TileOut tile_vertex_plain(TileInPlain in [[stage_in]], constant Uniforms &u [[buffer(1)]])
{
	float2 Point = in.pos;
	if(u.meta.z > 0.5f)
	{
		Point = Point * u.extra2.zw + u.extra2.xy;
	}
	TileOut Out;
	Out.position = float4(ProjectPoint(u, Point), 0.0f, 1.0f);
	Out.uv = float3(0.0f);
	return Out;
}

vertex TileOut tile_vertex_tex(TileIn in [[stage_in]], constant Uniforms &u [[buffer(1)]])
{
	float2 Point = in.pos;
	float3 TexCoord = float3(float(in.tex.x), float(in.tex.y), float(in.tex.z));
	if(u.meta.z > 0.5f)
	{
		Point = Point * u.extra2.zw + u.extra2.xy;
		float2 TexScale = float(in.tex.w) > 0.0f ? u.extra2.wz : u.extra2.zw;
		TexCoord.xy *= TexScale;
	}
	TileOut Out;
	Out.position = float4(ProjectPoint(u, Point), 0.0f, 1.0f);
	Out.uv = TexCoord;
	return Out;
}

fragment float4 tile_frag_color(TileOut in [[stage_in]], constant Uniforms &u [[buffer(0)]])
{
	return u.color;
}

fragment float4 tile_frag_tex(TileOut in [[stage_in]], constant Uniforms &u [[buffer(0)]], texture2d_array<float> tex [[texture(0)]], sampler smp [[sampler(0)]])
{
	if(u.meta.z > 0.5f)
	{
		float3 RealCoord = float3(fract(in.uv.xy), in.uv.z);
		float2 DX = dfdx(in.uv.xy);
		float2 DY = dfdy(in.uv.xy);
		uint Layer = min(uint(RealCoord.z + 0.5f), 255u);
		return tex.sample(smp, RealCoord.xy, Layer, gradient2d(DX, DY), min_lod_clamp(0.0f)) * u.color;
	}
	uint Layer = min(uint(in.uv.z + 0.5f), 255u);
	return tex.sample(smp, in.uv.xy, Layer) * u.color;
}

struct QuadIn
{
	float4 pos [[attribute(0)]];
	float4 color [[attribute(1)]];
	float2 uv [[attribute(2)]];
};

struct QuadOut
{
	float4 position [[position]];
	float4 color;
	float2 uv;
	float quadIndex;
};

vertex QuadOut quad_vertex(QuadIn in [[stage_in]], constant Uniforms &u [[buffer(1)]], constant float2 *offsets [[buffer(2)]], constant float *rotations [[buffer(3)]], uint vertexId [[vertex_id]])
{
	uint Index = 0u;
	if(u.meta.y < 0.5f)
	{
		Index = vertexId / 4u - uint(u.meta.x + 0.5f);
	}

	float2 Point = in.pos.xy;
	float Rotation = rotations[Index];
	if(Rotation != 0.0f)
	{
		Point = RotateAround(Point, in.pos.zw, Rotation);
	}
	Point += offsets[Index];

	QuadOut Out;
	Out.position = float4(ProjectPoint(u, Point), 0.0f, 1.0f);
	Out.color = in.color;
	Out.uv = in.uv;
	Out.quadIndex = float(Index);
	return Out;
}

fragment float4 quad_frag_color(QuadOut in [[stage_in]], constant float4 *colors [[buffer(0)]])
{
	uint Index = uint(in.quadIndex + 0.5f);
	return in.color * colors[Index];
}

fragment float4 quad_frag_tex(QuadOut in [[stage_in]], constant float4 *colors [[buffer(0)]], texture2d<float> tex [[texture(0)]], sampler smp [[sampler(0)]])
{
	uint Index = uint(in.quadIndex + 0.5f);
	return tex.sample(smp, in.uv) * in.color * colors[Index];
}

struct Tex3DIn
{
	float2 pos [[attribute(0)]];
	float4 color [[attribute(1)]];
	float3 uv [[attribute(2)]];
};

struct Tex3DOut
{
	float4 position [[position]];
	float3 uv;
	float4 color;
};

vertex Tex3DOut tex3d_vertex(Tex3DIn in [[stage_in]], constant Uniforms &u [[buffer(1)]])
{
	Tex3DOut Out;
	Out.position = float4(ProjectPoint(u, in.pos), 0.0f, 1.0f);
	Out.uv = in.uv;
	Out.color = in.color;
	return Out;
}

fragment float4 tex3d_frag_color(Tex3DOut in [[stage_in]])
{
	return in.color;
}

fragment float4 tex3d_frag_tex(Tex3DOut in [[stage_in]], texture2d_array<float> tex [[texture(0)]], sampler smp [[sampler(0)]])
{
	uint Layer = min(uint(in.uv.z + 0.5f), 255u);
	return tex.sample(smp, in.uv.xy, Layer) * in.color;
}

constant float2 g_aFullPos[4] = { float2(-1.0f, 1.0f), float2(1.0f, 1.0f), float2(-1.0f, -1.0f), float2(1.0f, -1.0f) };
constant float2 g_aFullUV[4] = { float2(0.0f, 0.0f), float2(1.0f, 0.0f), float2(0.0f, 1.0f), float2(1.0f, 1.0f) };

struct FullOut
{
	float4 position [[position]];
	float2 uv;
};

vertex FullOut fullscreen_vertex(uint vertexId [[vertex_id]])
{
	FullOut Out;
	Out.position = float4(g_aFullPos[vertexId], 0.0f, 1.0f);
	Out.uv = g_aFullUV[vertexId];
	return Out;
}

fragment float4 clear_frag(constant float4 &Color [[buffer(0)]])
{
	return float4(Color.rgb, 1.0f);
}

fragment float4 present_frag(FullOut in [[stage_in]], texture2d<float> tex [[texture(0)]], sampler smp [[sampler(0)]])
{
	return float4(tex.sample(smp, in.uv).rgb, 1.0f);
}

fragment float4 blur_frag(FullOut in [[stage_in]], texture2d<float> currentTex [[texture(0)]], texture2d<float> historyTex [[texture(1)]], sampler smp [[sampler(0)]], constant float4 &Params [[buffer(0)]])
{
	float Alpha = Params.x;
	float4 Current = currentTex.sample(smp, in.uv);
	float4 History = historyTex.sample(smp, in.uv);
	return History * Alpha + Current * (1.0f - Alpha);
}
)MSL";

	struct SBufferObject
	{
		SBufferObject() :
			m_pBuffer(nil), m_Size(0) {}
		id<MTLBuffer> m_pBuffer;
		size_t m_Size;
	};

	struct SBufferContainer
	{
		SBufferContainer() :
			m_Valid(false), m_Stride(0), m_VertBufferBindingIndex(-1) {}
		bool m_Valid;
		int m_Stride;
		int m_VertBufferBindingIndex;
	};

	struct STexture
	{
		STexture() :
			m_pTexture(nil), m_pArrayTexture(nil), m_Width(0), m_Height(0), m_RescaleCount(0), m_PixelSize(4), m_MemSize(0) {}
		id<MTLTexture> m_pTexture;
		id<MTLTexture> m_pArrayTexture;
		int m_Width;
		int m_Height;
		int m_RescaleCount;
		int m_PixelSize;
		size_t m_MemSize;
	};

	struct SMotionBlurState
	{
		SMotionBlurState() :
			m_pHistory0(nil), m_pHistory1(nil), m_Width(0), m_Height(0), m_ReadIndex(0), m_HistoryValid(false), m_EnabledLastFrame(false), m_LastTime(0) {}
		id<MTLTexture> m_pHistory0;
		id<MTLTexture> m_pHistory1;
		int m_Width;
		int m_Height;
		int m_ReadIndex;
		bool m_HistoryValid;
		bool m_EnabledLastFrame;
		int64_t m_LastTime;
	};
} // namespace

class CCommandProcessorFragment_Metal : public CCommandProcessorFragment_GLBase
{
	// Device and window resources
	id<MTLDevice> m_pDevice;
	id<MTLCommandQueue> m_pCommandQueue;
	CAMetalLayer *m_pMetalLayer;
	UIView *m_pRootView;
	UIView *m_pMetalView;
	id<MTLLibrary> m_pLibrary;
	id<MTLSamplerState> m_pSamplerRepeat;
	id<MTLSamplerState> m_pSamplerClamp;
	id<MTLTexture> m_pDummyTexture;
	id<MTLTexture> m_pDummyArrayTexture;

	// Render targets
	id<MTLTexture> m_pColorTexture;
	id<MTLTexture> m_pMSAATexture;
	id<MTLTexture> m_pPresentedTexture;
	int m_DrawableWidth = 0;
	int m_DrawableHeight = 0;
	int m_SampleCount = 1;

	// Viewport in drawable pixels (top-left origin) and in GL bottom-left coordinates for clipping
	int m_ViewportX = 0;
	int m_ViewportTop = 0;
	int m_ViewportWidth = 0;
	int m_ViewportHeight = 0;
	int m_ViewportYGL = 0;
	uint32_t m_CanvasWidth = 0;
	uint32_t m_CanvasHeight = 0;
	bool m_HasDisplayCutout = false;

	// Texture and buffer resources
	std::vector<STexture> m_vTextures;
	std::vector<SBufferObject> m_vBufferObjects;
	std::vector<SBufferContainer> m_vBufferContainers;
	id<MTLBuffer> m_pIndexBuffer;
	uint32_t m_IndexCapacity = 0;

	std::atomic<uint64_t> *m_pTextureMemoryUsage = nullptr;
	std::atomic<uint64_t> *m_pBufferMemoryUsage = nullptr;
	std::atomic<uint64_t> *m_pStreamMemoryUsage = nullptr;
	std::atomic<uint64_t> *m_pStagingMemoryUsage = nullptr;

	// Frame recording state
	id<MTLCommandBuffer> m_pFrameCommandBuffer;
	id<MTLRenderCommandEncoder> m_pEncoder;
	std::vector<id<MTLBuffer>> m_vTempBuffers;

	// Pipelines (program, blend mode)
	id<MTLRenderPipelineState> m_apPipelines[P_COUNT][3];

	// Motion blur
	SMotionBlurState m_MotionBlur;


	// ---- Helpers

	int SampleCountForRequest(uint32_t Requested)
	{
		if(Requested <= 1)
			return 1;
		uint32_t Wanted = std::min<uint32_t>(Requested, 16);
		while(Wanted > 1)
		{
			if([m_pDevice supportsTextureSampleCount:Wanted])
				return (int)Wanted;
			Wanted >>= 1;
		}
		return 1;
	}

	void ReleasePipelines()
	{
		for(int p = 0; p < P_COUNT; ++p)
		{
			for(int b = 0; b < 3; ++b)
			{
				if(m_apPipelines[p][b] != nil)
				{
					[m_apPipelines[p][b] release];
					m_apPipelines[p][b] = nil;
				}
			}
		}
	}

	MTLVertexDescriptor *CreateVertexDescriptor(int Layout)
	{
		if(Layout == LAYOUT_NONE)
			return nil;
		MTLVertexDescriptor *pDesc = [[MTLVertexDescriptor alloc] init];
		pDesc.layouts[0].stepFunction = MTLVertexStepFunctionPerVertex;
		if(Layout == LAYOUT_SVERTEX)
		{
			pDesc.layouts[0].stride = sizeof(CCommandBuffer::SVertex);
			pDesc.attributes[0].format = MTLVertexFormatFloat2;
			pDesc.attributes[0].offset = 0;
			pDesc.attributes[0].bufferIndex = 0;
			pDesc.attributes[1].format = MTLVertexFormatFloat2;
			pDesc.attributes[1].offset = 8;
			pDesc.attributes[1].bufferIndex = 0;
			pDesc.attributes[2].format = MTLVertexFormatUChar4Normalized;
			pDesc.attributes[2].offset = 16;
			pDesc.attributes[2].bufferIndex = 0;
		}
		else if(Layout == LAYOUT_TILE_PLAIN)
		{
			pDesc.layouts[0].stride = 8;
			pDesc.attributes[0].format = MTLVertexFormatFloat2;
			pDesc.attributes[0].offset = 0;
			pDesc.attributes[0].bufferIndex = 0;
		}
		else if(Layout == LAYOUT_TILE_TEX)
		{
			pDesc.layouts[0].stride = 16;
			pDesc.attributes[0].format = MTLVertexFormatFloat2;
			pDesc.attributes[0].offset = 0;
			pDesc.attributes[0].bufferIndex = 0;
			pDesc.attributes[1].format = MTLVertexFormatUChar4;
			pDesc.attributes[1].offset = 8;
			pDesc.attributes[1].bufferIndex = 0;
		}
		else if(Layout == LAYOUT_QUAD)
		{
			pDesc.layouts[0].stride = 28;
			pDesc.attributes[0].format = MTLVertexFormatFloat4;
			pDesc.attributes[0].offset = 0;
			pDesc.attributes[0].bufferIndex = 0;
			pDesc.attributes[1].format = MTLVertexFormatUChar4Normalized;
			pDesc.attributes[1].offset = 16;
			pDesc.attributes[1].bufferIndex = 0;
			pDesc.attributes[2].format = MTLVertexFormatFloat2;
			pDesc.attributes[2].offset = 20;
			pDesc.attributes[2].bufferIndex = 0;
		}
		else if(Layout == LAYOUT_TEX3D)
		{
			pDesc.layouts[0].stride = 20;
			pDesc.attributes[0].format = MTLVertexFormatFloat2;
			pDesc.attributes[0].offset = 0;
			pDesc.attributes[0].bufferIndex = 0;
			pDesc.attributes[1].format = MTLVertexFormatUChar4Normalized;
			pDesc.attributes[1].offset = 8;
			pDesc.attributes[1].bufferIndex = 0;
			pDesc.attributes[2].format = MTLVertexFormatFloat3;
			pDesc.attributes[2].offset = 12;
			pDesc.attributes[2].bufferIndex = 0;
		}
		return pDesc;
	}

	id<MTLRenderPipelineState> GetPipeline(int Program, EBlendMode BlendMode)
	{
		int BlendIndex = 0;
		const bool IsAppProgram = Program < P_CLEAR;
		if(IsAppProgram)
		{
			if(BlendMode == EBlendMode::ALPHA)
				BlendIndex = 1;
			else if(BlendMode == EBlendMode::ADDITIVE)
				BlendIndex = 2;
		}

		if(m_apPipelines[Program][BlendIndex] != nil)
			return m_apPipelines[Program][BlendIndex];

		MTLRenderPipelineDescriptor *pDesc = [[MTLRenderPipelineDescriptor alloc] init];
		id<MTLFunction> pVertexFunction = [m_pLibrary newFunctionWithName:[NSString stringWithUTF8String:s_apVertexFunctions[Program]]];
		id<MTLFunction> pFragmentFunction = [m_pLibrary newFunctionWithName:[NSString stringWithUTF8String:s_apFragmentFunctions[Program]]];
		if(pVertexFunction == nil || pFragmentFunction == nil)
		{
			log_error("gfx/metal", "Missing shader function for program %d", Program);
			if(pVertexFunction != nil)
				[pVertexFunction release];
			if(pFragmentFunction != nil)
				[pFragmentFunction release];
			[pDesc release];
			return nil;
		}
		pDesc.vertexFunction = pVertexFunction;
		pDesc.fragmentFunction = pFragmentFunction;
		MTLVertexDescriptor *pVertexDescriptor = CreateVertexDescriptor(s_aVertexLayouts[Program]);
		if(pVertexDescriptor != nil)
		{
			pDesc.vertexDescriptor = pVertexDescriptor;
			[pVertexDescriptor release];
		}

		if(Program == P_CLEAR)
		{
			pDesc.sampleCount = m_SampleCount;
			pDesc.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
		}
		else if(Program == P_PRESENT)
		{
			pDesc.sampleCount = 1;
			pDesc.colorAttachments[0].pixelFormat = m_pMetalLayer != nil ? m_pMetalLayer.pixelFormat : MTLPixelFormatBGRA8Unorm;
		}
		else if(Program == P_BLUR)
		{
			pDesc.sampleCount = 1;
			pDesc.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
		}
		else
		{
			pDesc.sampleCount = m_SampleCount;
			pDesc.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
		}

		if(IsAppProgram && BlendMode != EBlendMode::NONE)
		{
			MTLRenderPipelineColorAttachmentDescriptor *pAttachment = pDesc.colorAttachments[0];
			pAttachment.blendingEnabled = YES;
			pAttachment.sourceRGBBlendFactor = MTLBlendFactorSourceAlpha;
			pAttachment.destinationRGBBlendFactor = BlendMode == EBlendMode::ADDITIVE ? MTLBlendFactorOne : MTLBlendFactorOneMinusSourceAlpha;
			pAttachment.rgbBlendOperation = MTLBlendOperationAdd;
			pAttachment.sourceAlphaBlendFactor = MTLBlendFactorSourceAlpha;
			pAttachment.destinationAlphaBlendFactor = BlendMode == EBlendMode::ADDITIVE ? MTLBlendFactorOne : MTLBlendFactorOneMinusSourceAlpha;
			pAttachment.alphaBlendOperation = MTLBlendOperationAdd;
		}

		NSError *pError = nil;
		id<MTLRenderPipelineState> pState = [m_pDevice newRenderPipelineStateWithDescriptor:pDesc error:&pError];
		if(pState == nil)
		{
			log_error("gfx/metal", "Failed to create render pipeline %d (blend %d): %s", Program, BlendIndex, pError != nil ? [[pError localizedDescription] UTF8String] : "unknown error");
		}
		[pVertexFunction release];
		[pFragmentFunction release];
		[pDesc release];
		m_apPipelines[Program][BlendIndex] = pState; // retained by newRenderPipelineState...
		return pState;
	}

	void EnsureFrameCommand()
	{
		if(m_pFrameCommandBuffer == nil)
		{
			m_pFrameCommandBuffer = [[m_pCommandQueue commandBuffer] retain];
		}
	}

	void EnsureEncoder()
	{
		if(m_pEncoder != nil)
			return;
		EnsureFrameCommand();
		if(m_pFrameCommandBuffer == nil)
			return;

		MTLRenderPassDescriptor *pPass = [MTLRenderPassDescriptor renderPassDescriptor];
		pPass.colorAttachments[0].texture = (m_SampleCount > 1 && m_pMSAATexture != nil) ? m_pMSAATexture : m_pColorTexture;
		pPass.colorAttachments[0].loadAction = MTLLoadActionLoad;
		pPass.colorAttachments[0].storeAction = MTLStoreActionStore;
		m_pEncoder = [[m_pFrameCommandBuffer renderCommandEncoderWithDescriptor:pPass] retain];
	}

	void EndEncoder()
	{
		if(m_pEncoder != nil)
		{
			[m_pEncoder endEncoding];
			[m_pEncoder release];
			m_pEncoder = nil;
		}
	}

	void CommitFrameCommand(bool Wait)
	{
		EndEncoder();
		if(m_pFrameCommandBuffer != nil)
		{
			id<MTLCommandBuffer> pCommandBuffer = m_pFrameCommandBuffer;
			m_pFrameCommandBuffer = nil;
			if(Wait)
			{
				[pCommandBuffer commit];
				[pCommandBuffer waitUntilCompleted];
				if(pCommandBuffer.status == MTLCommandBufferStatusError)
				{
					log_error("gfx/metal", "Command buffer failed: %s", pCommandBuffer.error != nil ? [[pCommandBuffer.error localizedDescription] UTF8String] : "unknown error");
				}
				[pCommandBuffer release];
			}
			else
			{
				// Do not stall the CPU on the GPU every frame. The completion handler
				// reports errors and releases our reference once the GPU is done.
				[pCommandBuffer retain];
				[pCommandBuffer addCompletedHandler:^(id<MTLCommandBuffer> pBuffer) {
					if(pBuffer.status == MTLCommandBufferStatusError)
					{
						log_error("gfx/metal", "Command buffer failed: %s", pBuffer.error != nil ? [[pBuffer.error localizedDescription] UTF8String] : "unknown error");
					}
					[pBuffer release];
				}];
				[pCommandBuffer commit];
				[pCommandBuffer release];
			}
		}
		for(id<MTLBuffer> pBuffer : m_vTempBuffers)
		{
			[pBuffer release];
		}
		m_vTempBuffers.clear();
	}

	void CommitFrameCommand()
	{
		CommitFrameCommand(false);
	}

	void FlushFrameAndWait()
	{
		CommitFrameCommand(true);
	}

	id<MTLBuffer> CreateTempBuffer(const void *pData, size_t Size)
	{
		if(Size == 0)
			Size = 1;
		id<MTLBuffer> pBuffer = [m_pDevice newBufferWithBytes:pData length:Size options:MTLResourceStorageModeShared];
		if(pBuffer != nil)
			m_vTempBuffers.push_back(pBuffer);
		return pBuffer;
	}

	void WaitForCommandBuffer(id<MTLCommandBuffer> pCommandBuffer)
	{
		[pCommandBuffer commit];
		[pCommandBuffer waitUntilCompleted];
		if(pCommandBuffer.status == MTLCommandBufferStatusError)
		{
			log_error("gfx/metal", "Helper command buffer failed: %s", pCommandBuffer.error != nil ? [[pCommandBuffer.error localizedDescription] UTF8String] : "unknown error");
		}
	}

	void GenerateMipmaps(id<MTLTexture> pTexture)
	{
		if(pTexture == nil || pTexture.mipmapLevelCount <= 1 || m_pCommandQueue == nil)
			return;
		id<MTLCommandBuffer> pCommandBuffer = [m_pCommandQueue commandBuffer];
		id<MTLBlitCommandEncoder> pBlit = [pCommandBuffer blitCommandEncoder];
		[pBlit generateMipmapsForTexture:pTexture];
		[pBlit endEncoding];
		WaitForCommandBuffer(pCommandBuffer);
	}

	bool EnsureIndexCapacity(uint32_t RequiredIndices)
	{
		if(m_pIndexBuffer != nil && m_IndexCapacity >= RequiredIndices)
			return true;
		uint32_t NewCapacity = std::max<uint32_t>(RequiredIndices, CCommandBuffer::MAX_VERTICES / 4 * 6);
		NewCapacity = ((NewCapacity + 5) / 6) * 6;
		std::vector<uint32_t> vIndices(NewCapacity);
		uint32_t Primq = 0;
		for(uint32_t i = 0; i + 5 < NewCapacity; i += 6)
		{
			vIndices[i] = Primq;
			vIndices[i + 1] = Primq + 1;
			vIndices[i + 2] = Primq + 2;
			vIndices[i + 3] = Primq;
			vIndices[i + 4] = Primq + 2;
			vIndices[i + 5] = Primq + 3;
			Primq += 4;
		}
		id<MTLBuffer> pNewBuffer = [m_pDevice newBufferWithBytes:vIndices.data() length:(size_t)NewCapacity * sizeof(uint32_t) options:MTLResourceStorageModeShared];
		if(pNewBuffer == nil)
			return false;
		if(m_pIndexBuffer != nil)
			[m_pIndexBuffer release];
		m_pIndexBuffer = pNewBuffer;
		m_IndexCapacity = NewCapacity;
		return true;
	}

	bool PrepareIndexCapacity(uint32_t RequiredIndices)
	{
		if(m_pIndexBuffer != nil && m_IndexCapacity >= RequiredIndices)
			return true;
		FlushFrameAndWait();
		return EnsureIndexCapacity(RequiredIndices);
	}

	// ---- Render targets

	void ReleaseRenderTargets()
	{
		if(m_pColorTexture != nil)
		{
			[m_pColorTexture release];
			m_pColorTexture = nil;
		}
		if(m_pMSAATexture != nil)
		{
			[m_pMSAATexture release];
			m_pMSAATexture = nil;
		}
	}

	bool CreateRenderTargets()
	{
		ReleaseRenderTargets();
		if(m_DrawableWidth <= 0 || m_DrawableHeight <= 0 || m_pDevice == nil)
			return false;

		MTLTextureDescriptor *pColorDesc = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:(NSUInteger)m_DrawableWidth height:(NSUInteger)m_DrawableHeight mipmapped:NO];
		pColorDesc.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
		pColorDesc.storageMode = MTLStorageModePrivate;
		m_pColorTexture = [m_pDevice newTextureWithDescriptor:pColorDesc];
		if(m_pColorTexture == nil)
		{
			log_error("gfx/metal", "Failed to create color render target");
			return false;
		}

		if(m_SampleCount > 1)
		{
			MTLTextureDescriptor *pMsaaDesc = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:(NSUInteger)m_DrawableWidth height:(NSUInteger)m_DrawableHeight mipmapped:NO];
			pMsaaDesc.textureType = MTLTextureType2DMultisample;
			pMsaaDesc.sampleCount = (NSUInteger)m_SampleCount;
			pMsaaDesc.usage = MTLTextureUsageRenderTarget;
			pMsaaDesc.storageMode = MTLStorageModePrivate;
			m_pMSAATexture = [m_pDevice newTextureWithDescriptor:pMsaaDesc];
			if(m_pMSAATexture == nil)
			{
				log_error("gfx/metal", "Failed to create MSAA render target with %d samples", m_SampleCount);
				m_SampleCount = 1;
			}
		}

		// Clear the target once so that the first loaded frame is defined.
		id<MTLCommandBuffer> pCommandBuffer = [m_pCommandQueue commandBuffer];
		MTLRenderPassDescriptor *pPass = [MTLRenderPassDescriptor renderPassDescriptor];
		pPass.colorAttachments[0].texture = m_SampleCount > 1 && m_pMSAATexture != nil ? m_pMSAATexture : m_pColorTexture;
		pPass.colorAttachments[0].loadAction = MTLLoadActionClear;
		pPass.colorAttachments[0].storeAction = MTLStoreActionStore;
		pPass.colorAttachments[0].clearColor = MTLClearColorMake(0.0, 0.0, 0.0, 1.0);
		id<MTLRenderCommandEncoder> pEncoder = [pCommandBuffer renderCommandEncoderWithDescriptor:pPass];
		[pEncoder endEncoding];
		WaitForCommandBuffer(pCommandBuffer);

		return true;
	}

	void UpdateLayerDrawableSize()
	{
		if(m_pMetalLayer != nil && m_DrawableWidth > 0 && m_DrawableHeight > 0)
		{
			const CGSize Size = CGSizeMake(m_DrawableWidth, m_DrawableHeight);
			if(!CGSizeEqualToSize(m_pMetalLayer.drawableSize, Size))
				m_pMetalLayer.drawableSize = Size;
		}
	}

	// ---- Motion blur

	void DestroyMotionBlurTextures()
	{
		if(m_MotionBlur.m_pHistory0 != nil)
		{
			[m_MotionBlur.m_pHistory0 release];
			m_MotionBlur.m_pHistory0 = nil;
		}
		if(m_MotionBlur.m_pHistory1 != nil)
		{
			[m_MotionBlur.m_pHistory1 release];
			m_MotionBlur.m_pHistory1 = nil;
		}
		m_MotionBlur.m_Width = 0;
		m_MotionBlur.m_Height = 0;
		m_MotionBlur.m_ReadIndex = 0;
		m_MotionBlur.m_HistoryValid = false;
		m_MotionBlur.m_LastTime = 0;
	}

	bool EnsureMotionBlurTextures()
	{
		if(m_MotionBlur.m_pHistory0 != nil && m_MotionBlur.m_pHistory1 != nil && m_MotionBlur.m_Width == m_DrawableWidth && m_MotionBlur.m_Height == m_DrawableHeight)
			return true;
		DestroyMotionBlurTextures();
		if(m_DrawableWidth <= 0 || m_DrawableHeight <= 0)
			return false;
		MTLTextureDescriptor *pDesc = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:(NSUInteger)m_DrawableWidth height:(NSUInteger)m_DrawableHeight mipmapped:NO];
		pDesc.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
		pDesc.storageMode = MTLStorageModePrivate;
		m_MotionBlur.m_pHistory0 = [m_pDevice newTextureWithDescriptor:pDesc];
		m_MotionBlur.m_pHistory1 = [m_pDevice newTextureWithDescriptor:pDesc];
		if(m_MotionBlur.m_pHistory0 == nil || m_MotionBlur.m_pHistory1 == nil)
		{
			DestroyMotionBlurTextures();
			return false;
		}
		m_MotionBlur.m_Width = m_DrawableWidth;
		m_MotionBlur.m_Height = m_DrawableHeight;
		m_MotionBlur.m_ReadIndex = 0;
		return true;
	}

	// ---- Textures

	static bool TextureIsRed(const STexture &Texture) { return Texture.m_PixelSize == 1; }

	void ClearTextureSlot(int Slot, bool SubtractUsage)
	{
		if(Slot < 0 || Slot >= (int)m_vTextures.size())
			return;
		STexture &Texture = m_vTextures[Slot];
		if(SubtractUsage && m_pTextureMemoryUsage != nullptr && Texture.m_MemSize > 0)
		{
			m_pTextureMemoryUsage->store(m_pTextureMemoryUsage->load(std::memory_order_relaxed) - Texture.m_MemSize, std::memory_order_relaxed);
		}
		if(Texture.m_pTexture != nil)
		{
			[Texture.m_pTexture release];
			Texture.m_pTexture = nil;
		}
		if(Texture.m_pArrayTexture != nil)
		{
			[Texture.m_pArrayTexture release];
			Texture.m_pArrayTexture = nil;
		}
		Texture.m_Width = 0;
		Texture.m_Height = 0;
		Texture.m_RescaleCount = 0;
		Texture.m_PixelSize = 4;
		Texture.m_MemSize = 0;
	}

	void DestroyTexture(int Slot)
	{
		ClearTextureSlot(Slot, true);
	}

	id<MTLTexture> GetTexture2D(int Slot)
	{
		if(Slot < 0 || Slot >= (int)m_vTextures.size())
			return m_pDummyTexture;
		if(m_vTextures[Slot].m_pTexture == nil)
			return m_pDummyTexture;
		return m_vTextures[Slot].m_pTexture;
	}

	id<MTLTexture> GetTextureArray(int Slot)
	{
		if(Slot < 0 || Slot >= (int)m_vTextures.size())
			return m_pDummyArrayTexture;
		if(m_vTextures[Slot].m_pArrayTexture == nil)
			return m_pDummyArrayTexture;
		return m_vTextures[Slot].m_pArrayTexture;
	}

	void TextureUpdate(int Slot, int X, int Y, int Width, int Height, int Format, uint8_t *pTexData)
	{
		if(pTexData == nullptr)
			return;
		if(Slot < 0 || Slot >= (int)m_vTextures.size() || m_vTextures[Slot].m_pTexture == nil)
		{
			free(pTexData);
			return;
		}
		STexture &Texture = m_vTextures[Slot];
		const int PixelSize = Format == GL_RED ? 1 : Texture.m_PixelSize;
		if(Texture.m_RescaleCount > 0)
		{
			const int OldWidth = Width;
			const int OldHeight = Height;
			for(int i = 0; i < Texture.m_RescaleCount; ++i)
			{
				Width >>= 1;
				Height >>= 1;
				X /= 2;
				Y /= 2;
			}
			if(Width > 0 && Height > 0)
			{
				uint8_t *pTmpData = ResizeImage(pTexData, OldWidth, OldHeight, Width, Height, PixelSize);
				free(pTexData);
				pTexData = pTmpData;
			}
		}
		if(Width > 0 && Height > 0 && X >= 0 && Y >= 0 && X + Width <= Texture.m_Width && Y + Height <= Texture.m_Height)
		{
			[Texture.m_pTexture replaceRegion:MTLRegionMake2D((NSUInteger)X, (NSUInteger)Y, (NSUInteger)Width, (NSUInteger)Height) mipmapLevel:0 withBytes:pTexData bytesPerRow:(NSUInteger)(Width * PixelSize)];
		}
		free(pTexData);
	}

	void TextureCreate(int Slot, int Width, int Height, int Format, int Flags, uint8_t *pTexData)
	{
		while(Slot >= (int)m_vTextures.size())
		{
			m_vTextures.resize(std::max<size_t>(m_vTextures.size() * 2, (size_t)Slot + 1));
		}
		if(m_vTextures[Slot].m_pTexture != nil || m_vTextures[Slot].m_pArrayTexture != nil)
			DestroyTexture(Slot);

		const int PixelSize = Format == GL_RED ? 1 : 4;
		if(Format == GL_RGBA)
		{
			int MaxTexSize = 8192; // Safe 2D texture limit for iOS GPUs.
			if(Width > MaxTexSize || Height > MaxTexSize)
			{
				int OldWidth = Width;
				int OldHeight = Height;
				int RescaleCount = 0;
				do
				{
					Width >>= 1;
					Height >>= 1;
					++RescaleCount;
				} while((Width > MaxTexSize || Height > MaxTexSize) && Width > 1 && Height > 1);
				uint8_t *pTmpData = ResizeImage(pTexData, OldWidth, OldHeight, Width, Height, PixelSize);
				free(pTexData);
				pTexData = pTmpData;
				m_vTextures[Slot].m_RescaleCount = RescaleCount;
			}
		}
		m_vTextures[Slot].m_Width = Width;
		m_vTextures[Slot].m_Height = Height;
		m_vTextures[Slot].m_PixelSize = PixelSize;

		const bool NoMipmaps = (Flags & IGraphics::TEXLOAD_NO_MIPMAPS) != 0;
		int MipCount = 1;
		if(!NoMipmaps)
		{
			int LevelSize = std::max(Width, Height);
			while(LevelSize > 1)
			{
				LevelSize >>= 1;
				++MipCount;
			}
		}

		const bool IsRed = Format == GL_RED;
		if((Flags & IGraphics::TEXLOAD_NO_2D_TEXTURE) == 0)
		{
			MTLTextureDescriptor *pDesc = [[MTLTextureDescriptor alloc] init];
			pDesc.textureType = MTLTextureType2D;
			pDesc.pixelFormat = IsRed ? MTLPixelFormatR8Unorm : MTLPixelFormatRGBA8Unorm;
			pDesc.width = (NSUInteger)Width;
			pDesc.height = (NSUInteger)Height;
			pDesc.mipmapLevelCount = (NSUInteger)MipCount;
			pDesc.sampleCount = 1;
			pDesc.usage = MTLTextureUsageShaderRead;
			pDesc.storageMode = MTLStorageModeShared;
			id<MTLTexture> pTexture = [m_pDevice newTextureWithDescriptor:pDesc];
			[pDesc release];
			if(pTexture != nil)
			{
				[pTexture replaceRegion:MTLRegionMake2D(0, 0, (NSUInteger)Width, (NSUInteger)Height) mipmapLevel:0 withBytes:pTexData bytesPerRow:(NSUInteger)(Width * PixelSize)];
				if(MipCount > 1)
					GenerateMipmaps(pTexture);
				m_vTextures[Slot].m_pTexture = pTexture;
			}
		}

		if((Flags & (IGraphics::TEXLOAD_TO_2D_ARRAY_TEXTURE | IGraphics::TEXLOAD_TO_3D_TEXTURE)) != 0 && pTexData != nullptr && !IsRed)
		{
			int ConvertWidth = Width;
			int ConvertHeight = Height;
			if(ConvertWidth == 0 || (ConvertWidth % 16) != 0 || ConvertHeight == 0 || (ConvertHeight % 16) != 0)
			{
				int NewWidth = std::max(HighestBit(ConvertWidth), 16);
				int NewHeight = std::max(HighestBit(ConvertHeight), 16);
				uint8_t *pNewTexData = ResizeImage(pTexData, ConvertWidth, ConvertHeight, NewWidth, NewHeight, PixelSize);
				free(pTexData);
				pTexData = pNewTexData;
				ConvertWidth = NewWidth;
				ConvertHeight = NewHeight;
			}

			int Image3DWidth = 0;
			int Image3DHeight = 0;
			uint8_t *pImageData3D = static_cast<uint8_t *>(malloc((size_t)PixelSize * ConvertWidth * ConvertHeight));
			if(pImageData3D != nullptr)
			{
				Texture2DTo3D(pTexData, ConvertWidth, ConvertHeight, PixelSize, 16, 16, pImageData3D, Image3DWidth, Image3DHeight);

				MTLTextureDescriptor *pDesc = [[MTLTextureDescriptor alloc] init];
				pDesc.textureType = MTLTextureType2DArray;
				pDesc.pixelFormat = MTLPixelFormatRGBA8Unorm;
				pDesc.width = (NSUInteger)Image3DWidth;
				pDesc.height = (NSUInteger)Image3DHeight;
				pDesc.arrayLength = 256;
				pDesc.mipmapLevelCount = (NSUInteger)MipCount;
				pDesc.sampleCount = 1;
				pDesc.usage = MTLTextureUsageShaderRead;
				pDesc.storageMode = MTLStorageModeShared;
				id<MTLTexture> pArrayTexture = [m_pDevice newTextureWithDescriptor:pDesc];
				[pDesc release];
				if(pArrayTexture != nil)
				{
					const NSUInteger BytesPerRow = (NSUInteger)Image3DWidth * 4;
					const NSUInteger BytesPerImage = BytesPerRow * (NSUInteger)Image3DHeight;
					for(uint32_t Slice = 0; Slice < 256; ++Slice)
					{
						[pArrayTexture replaceRegion:MTLRegionMake2D(0, 0, (NSUInteger)Image3DWidth, (NSUInteger)Image3DHeight) mipmapLevel:0 slice:(NSUInteger)Slice withBytes:pImageData3D + (size_t)Slice * BytesPerImage bytesPerRow:BytesPerRow bytesPerImage:BytesPerImage];
					}
					if(MipCount > 1)
						GenerateMipmaps(pArrayTexture);
					m_vTextures[Slot].m_pArrayTexture = pArrayTexture;
				}
				free(pImageData3D);
			}
		}

		m_vTextures[Slot].m_MemSize = (size_t)Width * Height * PixelSize;
		int MemWidth = Width;
		int MemHeight = Height;
		while(MemWidth > 2 && MemHeight > 2)
		{
			MemWidth >>= 1;
			MemHeight >>= 1;
			m_vTextures[Slot].m_MemSize += (size_t)MemWidth * MemHeight * PixelSize;
		}
		if(m_pTextureMemoryUsage != nullptr)
			m_pTextureMemoryUsage->store(m_pTextureMemoryUsage->load(std::memory_order_relaxed) + m_vTextures[Slot].m_MemSize, std::memory_order_relaxed);

		free(pTexData);
	}

	// ---- Buffers

	void RebuildVertexBuffer(SBufferObject &Object, const void *pData, size_t Size)
	{
		if(Object.m_pBuffer != nil)
		{
			[Object.m_pBuffer release];
			Object.m_pBuffer = nil;
		}
		size_t AllocSize = Size > 0 ? Size : 1;
		if(pData != nullptr)
			Object.m_pBuffer = [m_pDevice newBufferWithBytes:pData length:AllocSize options:MTLResourceStorageModeShared];
		else
			Object.m_pBuffer = [m_pDevice newBufferWithLength:AllocSize options:MTLResourceStorageModeShared];
		if(m_pBufferMemoryUsage != nullptr && Object.m_Size > 0)
			m_pBufferMemoryUsage->store(m_pBufferMemoryUsage->load(std::memory_order_relaxed) - Object.m_Size, std::memory_order_relaxed);
		Object.m_Size = Size;
		if(m_pBufferMemoryUsage != nullptr && Size > 0)
			m_pBufferMemoryUsage->store(m_pBufferMemoryUsage->load(std::memory_order_relaxed) + Size, std::memory_order_relaxed);
	}

	id<MTLBuffer> GetContainerBuffer(const SBufferContainer &Container)
	{
		if(!Container.m_Valid || Container.m_VertBufferBindingIndex < 0 || Container.m_VertBufferBindingIndex >= (int)m_vBufferObjects.size())
			return nil;
		return m_vBufferObjects[Container.m_VertBufferBindingIndex].m_pBuffer;
	}

	// ---- State and draw helpers

	static void ComputePosMatrix(const CCommandBuffer::SState &State, MetalUniforms &Uniforms)
	{
		float r0[4] = {
			2.0f / (State.m_ScreenBR.x - State.m_ScreenTL.x),
			0.0f,
			0.0f,
			-((State.m_ScreenBR.x + State.m_ScreenTL.x) / (State.m_ScreenBR.x - State.m_ScreenTL.x)),
		};
		float r1[4] = {
			0.0f,
			2.0f / (State.m_ScreenTL.y - State.m_ScreenBR.y),
			0.0f,
			-((State.m_ScreenTL.y + State.m_ScreenBR.y) / (State.m_ScreenTL.y - State.m_ScreenBR.y)),
		};
		// bestclient rotation, same transformation as the OpenGL backend
		if(State.m_ScreenRotation.Active())
		{
			const int aColumns[3] = {0, 1, 3};
			for(int Column : aColumns)
			{
				const vec2 Transformed = State.m_ScreenRotation.Apply(vec2(r0[Column], -r1[Column]));
				r0[Column] = Transformed.x;
				r1[Column] = -Transformed.y;
			}
		}
		for(int i = 0; i < 4; ++i)
		{
			Uniforms.m_aPos0[i] = r0[i];
			Uniforms.m_aPos1[i] = r1[i];
		}
	}

	bool IsTexturedState(const CCommandBuffer::SState &State) const
	{
		return State.m_Texture >= 0 && State.m_Texture < (int)m_vTextures.size();
	}

	MTLScissorRect ComputeScissor(const CCommandBuffer::SState &State) const
	{
		MTLScissorRect Rect;
		if(State.m_ClipEnable)
		{
			int X = m_ViewportX + State.m_ClipX;
			int YGL = m_ViewportYGL + State.m_ClipY;
			int Top = m_DrawableHeight - (YGL + State.m_ClipH);
			int Left = std::clamp(X, 0, m_DrawableWidth);
			int Right = std::clamp(X + State.m_ClipW, 0, m_DrawableWidth);
			int TopClamped = std::clamp(Top, 0, m_DrawableHeight);
			int BottomClamped = std::clamp(Top + State.m_ClipH, 0, m_DrawableHeight);
			Rect.x = (NSUInteger)Left;
			Rect.y = (NSUInteger)TopClamped;
			Rect.width = (NSUInteger)std::max(0, Right - Left);
			Rect.height = (NSUInteger)std::max(0, BottomClamped - TopClamped);
		}
		else
		{
			Rect.x = 0;
			Rect.y = 0;
			Rect.width = (NSUInteger)std::max(0, m_DrawableWidth);
			Rect.height = (NSUInteger)std::max(0, m_DrawableHeight);
		}
		return Rect;
	}

	void SetViewportRect(int X, int Y, int Width, int Height)
	{
		MTLViewport Viewport;
		Viewport.originX = X;
		Viewport.originY = Y;
		Viewport.width = Width;
		Viewport.height = Height;
		Viewport.znear = 0.0;
		Viewport.zfar = 1.0;
		[m_pEncoder setViewport:Viewport];
	}

	void BeginDraw(const CCommandBuffer::SState &State, int Program)
	{
		EnsureEncoder();
		if(m_pEncoder == nil)
			return;
		id<MTLRenderPipelineState> pPipeline = GetPipeline(Program, State.m_BlendMode);
		if(pPipeline != nil)
			[m_pEncoder setRenderPipelineState:pPipeline];
		SetViewportRect(m_ViewportX, m_ViewportTop, m_ViewportWidth, m_ViewportHeight);
		[m_pEncoder setScissorRect:ComputeScissor(State)];
	}

	void BindUniforms(const MetalUniforms &Uniforms, bool FragmentToo)
	{
		[m_pEncoder setVertexBytes:&Uniforms length:sizeof(MetalUniforms) atIndex:1];
		if(FragmentToo)
			[m_pEncoder setFragmentBytes:&Uniforms length:sizeof(MetalUniforms) atIndex:0];
	}

	void BindTexture2D(id<MTLTexture> pTexture, id<MTLSamplerState> pSampler)
	{
		[m_pEncoder setFragmentTexture:(pTexture != nil ? pTexture : m_pDummyTexture) atIndex:0];
		[m_pEncoder setFragmentSamplerState:(pSampler != nil ? pSampler : m_pSamplerClamp) atIndex:0];
	}

	id<MTLSamplerState> SamplerForWrap(EWrapMode WrapMode) const
	{
		return WrapMode == EWrapMode::CLAMP ? m_pSamplerClamp : m_pSamplerRepeat;
	}

	// ---- Readback

	std::vector<uint8_t> ReadTextureRegion(id<MTLTexture> pTexture, int X, int Y, int Width, int Height)
	{
		std::vector<uint8_t> vResult;
		if(pTexture == nil || m_pCommandQueue == nil || Width <= 0 || Height <= 0)
			return vResult;
		int TexWidth = (int)pTexture.width;
		int TexHeight = (int)pTexture.height;
		int Left = std::clamp(X, 0, TexWidth);
		int Top = std::clamp(Y, 0, TexHeight);
		int ReadWidth = std::min(Width, TexWidth - Left);
		int ReadHeight = std::min(Height, TexHeight - Top);
		if(ReadWidth <= 0 || ReadHeight <= 0)
			return vResult;

		const NSUInteger BytesPerRow = (NSUInteger)ReadWidth * 4;
		const NSUInteger TotalBytes = BytesPerRow * (NSUInteger)ReadHeight;
		id<MTLBuffer> pBuffer = [m_pDevice newBufferWithLength:TotalBytes options:MTLResourceStorageModeShared];
		if(pBuffer == nil)
			return vResult;
		id<MTLCommandBuffer> pCommandBuffer = [m_pCommandQueue commandBuffer];
		id<MTLBlitCommandEncoder> pBlit = [pCommandBuffer blitCommandEncoder];
		[pBlit copyFromTexture:pTexture sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake((NSUInteger)Left, (NSUInteger)Top, 0) sourceSize:MTLSizeMake((NSUInteger)ReadWidth, (NSUInteger)ReadHeight, 1) toBuffer:pBuffer destinationOffset:0 destinationBytesPerRow:BytesPerRow destinationBytesPerImage:TotalBytes];
		[pBlit endEncoding];
		WaitForCommandBuffer(pCommandBuffer);

		vResult.resize((size_t)ReadWidth * ReadHeight * 4);
		// Copy row by row into the requested full-size region, leaving out-of-bounds pixels black.
		std::vector<uint8_t> vPacked((size_t)ReadWidth * ReadHeight * 4);
		mem_copy(vPacked.data(), pBuffer.contents, vPacked.size());
		[pBuffer release];

		vResult.assign((size_t)Width * Height * 4, 0);
		for(int Row = 0; Row < ReadHeight; ++Row)
		{
			int DstY = Top - Y + Row;
			if(DstY < 0 || DstY >= Height)
				continue;
			int DstX = Left - X;
			if(DstX < 0 || DstX + ReadWidth > Width)
				continue;
			mem_copy(vResult.data() + ((size_t)DstY * Width + DstX) * 4, vPacked.data() + (size_t)Row * ReadWidth * 4, (size_t)ReadWidth * 4);
		}
		return vResult;
	}

	bool GetPresentedImageData(uint32_t &Width, uint32_t &Height, CImageInfo::EImageFormat &Format, std::vector<uint8_t> &vDstData) override
	{
		if(m_pPresentedTexture == nil || m_CanvasWidth == 0 || m_CanvasHeight == 0)
			return false;
		std::vector<uint8_t> vData = ReadTextureRegion(m_pPresentedTexture, m_ViewportX, m_ViewportTop, (int)m_CanvasWidth, (int)m_CanvasHeight);
		Width = m_CanvasWidth;
		Height = m_CanvasHeight;
		Format = CImageInfo::FORMAT_RGBA;
		vDstData = std::move(vData);
		return true;
	}

	// ---- Frame presentation

	void PresentFrame()
	{
		if(m_DrawableWidth <= 0 || m_DrawableHeight <= 0 || m_pColorTexture == nil || m_pCommandQueue == nil)
			return;

		EnsureFrameCommand();
		if(m_pFrameCommandBuffer == nil)
			return;
		EndEncoder();

		id<MTLTexture> pFinalTexture = m_pColorTexture;

		// Resolve MSAA into the color texture.
		if(m_SampleCount > 1 && m_pMSAATexture != nil && m_pColorTexture != nil)
		{
			MTLRenderPassDescriptor *pPass = [MTLRenderPassDescriptor renderPassDescriptor];
			pPass.colorAttachments[0].texture = m_pMSAATexture;
			pPass.colorAttachments[0].loadAction = MTLLoadActionLoad;
			pPass.colorAttachments[0].storeAction = MTLStoreActionMultisampleResolve;
			pPass.colorAttachments[0].resolveTexture = m_pColorTexture;
			pPass.colorAttachments[0].resolveLevel = 0;
			pPass.colorAttachments[0].resolveSlice = 0;
			id<MTLRenderCommandEncoder> pResolveEncoder = [m_pFrameCommandBuffer renderCommandEncoderWithDescriptor:pPass];
			[pResolveEncoder endEncoding];
		}

		// Motion blur: blend the previous frame into the current frame and keep the result as history.
		const bool Enabled = BcMotionBlurEnabled();
		if(Enabled != m_MotionBlur.m_EnabledLastFrame)
		{
			m_MotionBlur.m_HistoryValid = false;
			m_MotionBlur.m_LastTime = 0;
			m_MotionBlur.m_EnabledLastFrame = Enabled;
		}

		if(Enabled && EnsureMotionBlurTextures())
		{
			if(!m_MotionBlur.m_HistoryValid)
			{
				id<MTLBlitCommandEncoder> pBlit = [m_pFrameCommandBuffer blitCommandEncoder];
				[pBlit copyFromTexture:m_pColorTexture sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake((NSUInteger)m_DrawableWidth, (NSUInteger)m_DrawableHeight, 1) toTexture:m_MotionBlur.m_pHistory0 destinationSlice:0 destinationLevel:0 destinationOrigin:MTLOriginMake(0, 0, 0)];
				[pBlit copyFromTexture:m_pColorTexture sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake((NSUInteger)m_DrawableWidth, (NSUInteger)m_DrawableHeight, 1) toTexture:m_MotionBlur.m_pHistory1 destinationSlice:0 destinationLevel:0 destinationOrigin:MTLOriginMake(0, 0, 0)];
				[pBlit endEncoding];
				m_MotionBlur.m_HistoryValid = true;
			}
			else
			{
				const int ReadIndex = m_MotionBlur.m_ReadIndex;
				const int WriteIndex = 1 - ReadIndex;
				id<MTLTexture> pReadTexture = ReadIndex == 0 ? m_MotionBlur.m_pHistory0 : m_MotionBlur.m_pHistory1;
				id<MTLTexture> pWriteTexture = WriteIndex == 0 ? m_MotionBlur.m_pHistory0 : m_MotionBlur.m_pHistory1;

				const float StrengthT = g_Config.m_BcMotionBlurStrength / 95.0f;
				const float RefAlpha60 = StrengthT * StrengthT * 0.58f;
				const float FrameTime = BcMotionBlurAdvanceFrameTime(m_MotionBlur.m_LastTime);
				const float BlendAlpha = BcMotionBlurPersistence(RefAlpha60, FrameTime);
				if(BlendAlpha > 0.0f)
				{
					id<MTLRenderPipelineState> pPipeline = GetPipeline(P_BLUR, EBlendMode::NONE);
					if(pPipeline != nil)
					{
						MTLRenderPassDescriptor *pPass = [MTLRenderPassDescriptor renderPassDescriptor];
						pPass.colorAttachments[0].texture = pWriteTexture;
						pPass.colorAttachments[0].loadAction = MTLLoadActionDontCare;
						pPass.colorAttachments[0].storeAction = MTLStoreActionStore;
						id<MTLRenderCommandEncoder> pEncoder = [m_pFrameCommandBuffer renderCommandEncoderWithDescriptor:pPass];
						[pEncoder setRenderPipelineState:pPipeline];
						MTLViewport Viewport = {0.0, 0.0, (double)m_DrawableWidth, (double)m_DrawableHeight, 0.0, 1.0};
						[pEncoder setViewport:Viewport];
						float aParams[4] = {BlendAlpha, 0.0f, 0.0f, 0.0f};
						[pEncoder setFragmentBytes:aParams length:sizeof(aParams) atIndex:0];
						[pEncoder setFragmentTexture:m_pColorTexture atIndex:0];
						[pEncoder setFragmentTexture:pReadTexture atIndex:1];
						[pEncoder setFragmentSamplerState:m_pSamplerClamp atIndex:0];
						[pEncoder drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
						[pEncoder endEncoding];
						pFinalTexture = pWriteTexture;
						m_MotionBlur.m_ReadIndex = WriteIndex;
					}
				}
			}
		}

		m_pPresentedTexture = pFinalTexture;

		id<CAMetalDrawable> pDrawable = [m_pMetalLayer nextDrawable];
		if(pDrawable == nil)
		{
			static int s_NilDrawableLogs = 0;
			if(s_NilDrawableLogs < 5)
			{
				log_warn("gfx/metal", "No Metal drawable available (drawableSize %.0fx%.0f)", (double)m_pMetalLayer.drawableSize.width, (double)m_pMetalLayer.drawableSize.height);
				s_NilDrawableLogs++;
			}
		}
		if(pDrawable != nil)
		{
			static bool s_LoggedFirstPresent = false;
			if(!s_LoggedFirstPresent)
			{
				log_info("gfx/metal", "First frame presented (%dx%d drawable, %dx%d render target)", (int)pDrawable.texture.width, (int)pDrawable.texture.height, m_DrawableWidth, m_DrawableHeight);
				s_LoggedFirstPresent = true;
			}
			MTLRenderPassDescriptor *pPass = [MTLRenderPassDescriptor renderPassDescriptor];
			pPass.colorAttachments[0].texture = pDrawable.texture;
			pPass.colorAttachments[0].loadAction = MTLLoadActionClear;
			pPass.colorAttachments[0].storeAction = MTLStoreActionStore;
			pPass.colorAttachments[0].clearColor = MTLClearColorMake(0.0, 0.0, 0.0, 1.0);
			id<MTLRenderCommandEncoder> pEncoder = [m_pFrameCommandBuffer renderCommandEncoderWithDescriptor:pPass];
			id<MTLRenderPipelineState> pPipeline = GetPipeline(P_PRESENT, EBlendMode::NONE);
			if(pPipeline != nil)
			{
				[pEncoder setRenderPipelineState:pPipeline];
				MTLViewport Viewport = {0.0, 0.0, (double)pDrawable.texture.width, (double)pDrawable.texture.height, 0.0, 1.0};
				[pEncoder setViewport:Viewport];
				[pEncoder setFragmentTexture:pFinalTexture atIndex:0];
				[pEncoder setFragmentSamplerState:m_pSamplerClamp atIndex:0];
				[pEncoder drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
			}
			[pEncoder endEncoding];
			[m_pFrameCommandBuffer presentDrawable:pDrawable];
		}

		CommitFrameCommand();
	}

	// ---- Commands

	void Cmd_PreInit(const SCommand_PreInit *pCommand)
	{
		g_aMetalLastError[0] = '\0';
		m_pDevice = MTLCreateSystemDefaultDevice();
		if(m_pDevice == nil)
		{
			MetalSetError("Metal is not available on this device");
			return;
		}
		m_pCommandQueue = [m_pDevice newCommandQueue];
		if(m_pCommandQueue == nil)
		{
			MetalSetError("Failed to create Metal command queue");
			return;
		}

		log_info("gfx/metal", "Metal device: %s", m_pDevice.name != nil ? [m_pDevice.name UTF8String] : "unknown");

		// Create a dedicated Metal view as a subview of the SDL UIKit view.
		SDL_SysWMinfo Info;
		SDL_VERSION(&Info.version);
		if(SDL_GetWindowWMInfo(pCommand->m_pWindow, &Info) == SDL_TRUE)
		{
			UIWindow *pUiWindow = Info.info.uikit.window;
			UIView *pRootView = pUiWindow.rootViewController.view;
			if(pRootView != nil)
			{
				CGRect Bounds = pRootView.bounds;
				if(Bounds.size.width <= 0.0 || Bounds.size.height <= 0.0)
					Bounds = pUiWindow.bounds;
				const CGFloat Scale = MetalScaleForView(pRootView);
				log_info("gfx/metal", "Creating Metal view (%.0fx%.0f points, scale %.1f)", (double)Bounds.size.width, (double)Bounds.size.height, (double)Scale);

				m_pRootView = [pRootView retain];
				m_pMetalView = [[BcMetalView alloc] initWithFrame:Bounds];
				m_pMetalView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
				m_pMetalView.userInteractionEnabled = NO;
				m_pMetalView.opaque = YES;
				m_pMetalView.backgroundColor = [UIColor blackColor];
				m_pMetalView.contentScaleFactor = Scale;

				m_pMetalLayer = (CAMetalLayer *)m_pMetalView.layer;
				[m_pMetalLayer retain];
				m_pMetalLayer.device = m_pDevice;
				m_pMetalLayer.pixelFormat = MTLPixelFormatBGRA8Unorm;
				m_pMetalLayer.framebufferOnly = YES;
				m_pMetalLayer.opaque = YES;
				m_pMetalLayer.contentsScale = Scale;
				m_pMetalLayer.frame = m_pMetalView.bounds;
				m_pMetalLayer.drawableSize = CGSizeMake(std::max<uint32_t>(1, pCommand->m_Width), std::max<uint32_t>(1, pCommand->m_Height));
				[pRootView addSubview:m_pMetalView];
				log_info("gfx/metal", "Metal view added (frame %.0fx%.0f, drawable %.0fx%.0f)", (double)m_pMetalLayer.frame.size.width, (double)m_pMetalLayer.frame.size.height, (double)m_pMetalLayer.drawableSize.width, (double)m_pMetalLayer.drawableSize.height);
			}
			else
			{
				MetalSetError("SDL UIKit root view is not available");
			}
		}
		else
		{
			MetalSetError("Failed to get SDL window info: %s", SDL_GetError());
		}

		// Fill GPU information strings.
		if(pCommand->m_pVendorString != nullptr)
			str_copy(pCommand->m_pVendorString, "Apple", GPU_INFO_STRING_SIZE);
		if(pCommand->m_pRendererString != nullptr)
			str_copy(pCommand->m_pRendererString, m_pDevice.name != nil ? [m_pDevice.name UTF8String] : "Apple GPU", GPU_INFO_STRING_SIZE);
		if(pCommand->m_pVersionString != nullptr)
			str_copy(pCommand->m_pVersionString, "Metal 2.2", GPU_INFO_STRING_SIZE);
		if(pCommand->m_pGpuList != nullptr)
		{
			pCommand->m_pGpuList->m_vGpus.clear();
			STWGraphicGpu::STWGraphicGpuItem Gpu;
			str_copy(Gpu.m_aName, m_pDevice.name != nil ? [m_pDevice.name UTF8String] : "Apple GPU", sizeof(Gpu.m_aName));
			Gpu.m_GpuType = STWGraphicGpu::GRAPHICS_GPU_TYPE_INTEGRATED;
			pCommand->m_pGpuList->m_vGpus.push_back(Gpu);
			pCommand->m_pGpuList->m_AutoGpu = Gpu;
		}
	}

	void Cmd_Init(const SCommand_Init *pCommand)
	{
		m_pTextureMemoryUsage = pCommand->m_pTextureMemoryUsage;
		m_pBufferMemoryUsage = pCommand->m_pBufferMemoryUsage;
		m_pStreamMemoryUsage = pCommand->m_pStreamMemoryUsage;
		m_pStagingMemoryUsage = pCommand->m_pStagingMemoryUsage;
		if(m_pTextureMemoryUsage != nullptr)
			m_pTextureMemoryUsage->store(0, std::memory_order_relaxed);
		if(m_pBufferMemoryUsage != nullptr)
			m_pBufferMemoryUsage->store(0, std::memory_order_relaxed);
		if(m_pStreamMemoryUsage != nullptr)
			m_pStreamMemoryUsage->store(0, std::memory_order_relaxed);
		if(m_pStagingMemoryUsage != nullptr)
			m_pStagingMemoryUsage->store(0, std::memory_order_relaxed);

		if(pCommand->m_pReadPresentedImageDataFunc != nullptr)
		{
			*pCommand->m_pReadPresentedImageDataFunc = [this](uint32_t &Width, uint32_t &Height, CImageInfo::EImageFormat &Format, std::vector<uint8_t> &vDstData) {
				return GetPresentedImageData(Width, Height, Format, vDstData);
			};
		}

		if(m_pDevice == nil || m_pCommandQueue == nil || m_pMetalLayer == nil)
		{
			if(g_aMetalLastError[0] == '\0')
				MetalSetError("Metal was not initialized correctly");
			if(pCommand->m_pInitError != nullptr)
				*pCommand->m_pInitError = 1;
			return;
		}

		m_DrawableWidth = (int)pCommand->m_Width;
		m_DrawableHeight = (int)pCommand->m_Height;
		if(m_DrawableWidth <= 0)
			m_DrawableWidth = 1;
		if(m_DrawableHeight <= 0)
			m_DrawableHeight = 1;
		m_ViewportWidth = m_DrawableWidth;
		m_ViewportHeight = m_DrawableHeight;
		m_ViewportTop = 0;
		m_ViewportX = 0;
		m_ViewportYGL = 0;
		m_CanvasWidth = (uint32_t)m_DrawableWidth;
		m_CanvasHeight = (uint32_t)m_DrawableHeight;
		m_HasDisplayCutout = false;

		// Compile the embedded MSL shaders.
		MTLCompileOptions *pOptions = [[MTLCompileOptions alloc] init];
		pOptions.languageVersion = MTLLanguageVersion2_2;
		NSError *pError = nil;
		m_pLibrary = [m_pDevice newLibraryWithSource:[NSString stringWithUTF8String:s_pMetalShaderSource] options:pOptions error:&pError];
		[pOptions release];
		if(m_pLibrary == nil)
		{
			MetalSetError("Failed to compile Metal shaders: %s", pError != nil ? [[pError localizedDescription] UTF8String] : "unknown error");
			if(pCommand->m_pInitError != nullptr)
				*pCommand->m_pInitError = 1;
			return;
		}

		// Samplers.
		{
			MTLSamplerDescriptor *pDesc = [[MTLSamplerDescriptor alloc] init];
			pDesc.minFilter = MTLSamplerMinMagFilterLinear;
			pDesc.magFilter = MTLSamplerMinMagFilterLinear;
			pDesc.mipFilter = MTLSamplerMipFilterLinear;
			pDesc.sAddressMode = MTLSamplerAddressModeRepeat;
			pDesc.tAddressMode = MTLSamplerAddressModeRepeat;
			pDesc.rAddressMode = MTLSamplerAddressModeRepeat;
			m_pSamplerRepeat = [m_pDevice newSamplerStateWithDescriptor:pDesc];
			pDesc.sAddressMode = MTLSamplerAddressModeClampToEdge;
			pDesc.tAddressMode = MTLSamplerAddressModeClampToEdge;
			pDesc.rAddressMode = MTLSamplerAddressModeClampToEdge;
			m_pSamplerClamp = [m_pDevice newSamplerStateWithDescriptor:pDesc];
			[pDesc release];
		}

		// Dummy textures used when a slot has no texture.
		{
			MTLTextureDescriptor *pDesc = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:1 height:1 mipmapped:NO];
			pDesc.usage = MTLTextureUsageShaderRead;
			pDesc.storageMode = MTLStorageModeShared;
			m_pDummyTexture = [m_pDevice newTextureWithDescriptor:pDesc];
			const uint8_t aWhite[4] = {255, 255, 255, 255};
			[m_pDummyTexture replaceRegion:MTLRegionMake2D(0, 0, 1, 1) mipmapLevel:0 withBytes:aWhite bytesPerRow:4];

			MTLTextureDescriptor *pArrayDesc = [[MTLTextureDescriptor alloc] init];
			pArrayDesc.textureType = MTLTextureType2DArray;
			pArrayDesc.pixelFormat = MTLPixelFormatRGBA8Unorm;
			pArrayDesc.width = 1;
			pArrayDesc.height = 1;
			pArrayDesc.arrayLength = 256;
			pArrayDesc.mipmapLevelCount = 1;
			pArrayDesc.usage = MTLTextureUsageShaderRead;
			pArrayDesc.storageMode = MTLStorageModeShared;
			m_pDummyArrayTexture = [m_pDevice newTextureWithDescriptor:pArrayDesc];
			[pArrayDesc release];
			const uint8_t aBlack[4] = {0, 0, 0, 0};
			for(uint32_t Slice = 0; Slice < 256; ++Slice)
				[m_pDummyArrayTexture replaceRegion:MTLRegionMake2D(0, 0, 1, 1) mipmapLevel:0 slice:(NSUInteger)Slice withBytes:aBlack bytesPerRow:4 bytesPerImage:4];
		}

		m_vTextures.resize(CCommandBuffer::MAX_TEXTURES);
		m_vBufferObjects.clear();
		m_vBufferContainers.clear();

		for(int p = 0; p < P_COUNT; ++p)
			for(int b = 0; b < 3; ++b)
				m_apPipelines[p][b] = nil;

		if(!EnsureIndexCapacity(CCommandBuffer::MAX_VERTICES / 4 * 6))
		{
			MetalSetError("Failed to create Metal index buffer");
			if(pCommand->m_pInitError != nullptr)
				*pCommand->m_pInitError = 1;
			return;
		}

		// Determine the FSAA sample count.
		uint32_t RequestedSamples = pCommand->m_pFsaaSamples != nullptr ? (uint32_t)std::clamp(*pCommand->m_pFsaaSamples, 0, 8) : 1u;
		if(RequestedSamples == 0)
			RequestedSamples = 1;
		m_SampleCount = SampleCountForRequest(RequestedSamples);
		if(pCommand->m_pFsaaSamples != nullptr)
			*pCommand->m_pFsaaSamples = m_SampleCount > 1 ? m_SampleCount : 0;

		UpdateLayerDrawableSize();
		if(!CreateRenderTargets())
		{
			MetalSetError("Failed to create Metal render targets");
			if(pCommand->m_pInitError != nullptr)
				*pCommand->m_pInitError = 1;
			return;
		}

		// Capabilities: match the modern GLES3 backend.
		if(pCommand->m_pCapabilities != nullptr)
		{
			SBackendCapabilities &Capabilities = *pCommand->m_pCapabilities;
			Capabilities.m_TileBuffering = true;
			Capabilities.m_QuadBuffering = true;
			Capabilities.m_TextBuffering = true;
			Capabilities.m_QuadContainerBuffering = true;
			Capabilities.m_MipMapping = true;
			Capabilities.m_NPOTTextures = true;
			Capabilities.m_3DTextures = false;
			Capabilities.m_2DArrayTextures = true;
			Capabilities.m_2DArrayTexturesAsExtension = false;
			Capabilities.m_ShaderSupport = true;
			Capabilities.m_TrianglesAsQuads = true;
			Capabilities.m_ContextMajor = 2;
			Capabilities.m_ContextMinor = 2;
			Capabilities.m_ContextPatch = 0;
		}

		if(pCommand->m_pInitError != nullptr)
			*pCommand->m_pInitError = 0;
		log_info("gfx/metal", "Metal backend initialized (%dx%d, %d MSAA sample(s))", m_DrawableWidth, m_DrawableHeight, m_SampleCount);
	}

	void DestroyAllResources()
	{
		DestroyMotionBlurTextures();
		for(int i = 0; i < (int)m_vTextures.size(); ++i)
			ClearTextureSlot(i, false);
		m_vTextures.clear();
		for(SBufferObject &Object : m_vBufferObjects)
		{
			if(Object.m_pBuffer != nil)
			{
				[Object.m_pBuffer release];
				Object.m_pBuffer = nil;
			}
		}
		m_vBufferObjects.clear();
		m_vBufferContainers.clear();
		if(m_pIndexBuffer != nil)
		{
			[m_pIndexBuffer release];
			m_pIndexBuffer = nil;
		}
		m_IndexCapacity = 0;
		ReleaseRenderTargets();
		ReleasePipelines();
		if(m_pSamplerRepeat != nil)
		{
			[m_pSamplerRepeat release];
			m_pSamplerRepeat = nil;
		}
		if(m_pSamplerClamp != nil)
		{
			[m_pSamplerClamp release];
			m_pSamplerClamp = nil;
		}
		if(m_pDummyTexture != nil)
		{
			[m_pDummyTexture release];
			m_pDummyTexture = nil;
		}
		if(m_pDummyArrayTexture != nil)
		{
			[m_pDummyArrayTexture release];
			m_pDummyArrayTexture = nil;
		}
		if(m_pLibrary != nil)
		{
			[m_pLibrary release];
			m_pLibrary = nil;
		}
		m_pPresentedTexture = nil;
	}

	void Cmd_Shutdown(const SCommand_Shutdown *pCommand)
	{
		FlushFrameAndWait();
		DestroyAllResources();
	}

	void Cmd_PostShutdown(const SCommand_PostShutdown *pCommand)
	{
		if(m_pMetalView != nil)
		{
			[m_pMetalView removeFromSuperview];
			[m_pMetalView release];
			m_pMetalView = nil;
		}
		if(m_pRootView != nil)
		{
			[m_pRootView release];
			m_pRootView = nil;
		}
		if(m_pMetalLayer != nil)
		{
			[m_pMetalLayer release];
			m_pMetalLayer = nil;
		}
		if(m_pCommandQueue != nil)
		{
			[m_pCommandQueue release];
			m_pCommandQueue = nil;
		}
		if(m_pDevice != nil)
		{
			[m_pDevice release];
			m_pDevice = nil;
		}
	}

	void Cmd_Texture_Destroy(const CCommandBuffer::SCommand_Texture_Destroy *pCommand)
	{
		FlushFrameAndWait();
		DestroyTexture(pCommand->m_Slot);
	}

	void Cmd_Texture_Create(const CCommandBuffer::SCommand_Texture_Create *pCommand)
	{
		FlushFrameAndWait();
		TextureCreate(pCommand->m_Slot, (int)pCommand->m_Width, (int)pCommand->m_Height, GL_RGBA, pCommand->m_Flags, pCommand->m_pData);
	}

	void Cmd_TextTexture_Update(const CCommandBuffer::SCommand_TextTexture_Update *pCommand)
	{
		FlushFrameAndWait();
		TextureUpdate(pCommand->m_Slot, pCommand->m_X, pCommand->m_Y, (int)pCommand->m_Width, (int)pCommand->m_Height, GL_RED, pCommand->m_pData);
	}

	void Cmd_Texture_Update(const CCommandBuffer::SCommand_Texture_Update *pCommand)
	{
		FlushFrameAndWait();
		TextureUpdate(pCommand->m_Slot, pCommand->m_X, pCommand->m_Y, (int)pCommand->m_Width, (int)pCommand->m_Height, GL_RGBA, pCommand->m_pData);
	}

	void Cmd_TextTextures_Destroy(const CCommandBuffer::SCommand_TextTextures_Destroy *pCommand)
	{
		FlushFrameAndWait();
		DestroyTexture(pCommand->m_Slot);
		DestroyTexture(pCommand->m_SlotOutline);
	}

	void Cmd_TextTextures_Create(const CCommandBuffer::SCommand_TextTextures_Create *pCommand)
	{
		FlushFrameAndWait();
		TextureCreate(pCommand->m_Slot, (int)pCommand->m_Width, (int)pCommand->m_Height, GL_RED, IGraphics::TEXLOAD_NO_MIPMAPS, pCommand->m_pTextData);
		TextureCreate(pCommand->m_SlotOutline, (int)pCommand->m_Width, (int)pCommand->m_Height, GL_RED, IGraphics::TEXLOAD_NO_MIPMAPS, pCommand->m_pTextOutlineData);
	}

	void Cmd_Clear(const CCommandBuffer::SCommand_Clear *pCommand)
	{
		EnsureEncoder();
		if(m_pEncoder == nil)
			return;
		id<MTLRenderPipelineState> pPipeline = GetPipeline(P_CLEAR, EBlendMode::NONE);
		if(pPipeline == nil)
			return;
		[m_pEncoder setRenderPipelineState:pPipeline];
		SetViewportRect(0, 0, m_DrawableWidth, m_DrawableHeight);

		auto DrawClear = [&](float R, float G, float B, float A, int X, int Y, int W, int H) {
			MTLScissorRect Scissor;
			Scissor.x = (NSUInteger)std::clamp(X, 0, m_DrawableWidth);
			Scissor.y = (NSUInteger)std::clamp(Y, 0, m_DrawableHeight);
			Scissor.width = (NSUInteger)std::clamp(W, 0, m_DrawableWidth - (int)Scissor.x);
			Scissor.height = (NSUInteger)std::clamp(H, 0, m_DrawableHeight - (int)Scissor.y);
			[m_pEncoder setScissorRect:Scissor];
			float aColor[4] = {R, G, B, A};
			[m_pEncoder setFragmentBytes:aColor length:sizeof(aColor) atIndex:0];
			[m_pEncoder drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
		};

		if(m_HasDisplayCutout)
		{
			DrawClear(0.0f, 0.0f, 0.0f, 1.0f, 0, 0, m_DrawableWidth, m_DrawableHeight);
			DrawClear(pCommand->m_Color.r, pCommand->m_Color.g, pCommand->m_Color.b, 1.0f, m_ViewportX, m_ViewportTop, m_ViewportWidth, m_ViewportHeight);
		}
		else
		{
			DrawClear(pCommand->m_Color.r, pCommand->m_Color.g, pCommand->m_Color.b, 1.0f, 0, 0, m_DrawableWidth, m_DrawableHeight);
		}
	}

	void Cmd_Update_Viewport(const CCommandBuffer::SCommand_Update_Viewport *pCommand)
	{
		m_ViewportX = pCommand->m_X;
		m_ViewportTop = pCommand->m_Y;
		m_ViewportWidth = pCommand->m_Width;
		m_ViewportHeight = pCommand->m_Height;
		m_ViewportYGL = pCommand->m_DrawableHeight - pCommand->m_Y - pCommand->m_Height;
		if(pCommand->m_ByResize)
		{
			m_CanvasWidth = (uint32_t)pCommand->m_Width;
			m_CanvasHeight = (uint32_t)pCommand->m_Height;
			m_HasDisplayCutout = pCommand->m_Width != pCommand->m_DrawableWidth;
		}

		if(pCommand->m_DrawableWidth > 0 && pCommand->m_DrawableHeight > 0 &&
			(m_DrawableWidth != pCommand->m_DrawableWidth || m_DrawableHeight != pCommand->m_DrawableHeight))
		{
			FlushFrameAndWait();
			m_DrawableWidth = pCommand->m_DrawableWidth;
			m_DrawableHeight = pCommand->m_DrawableHeight;
			UpdateLayerDrawableSize();
			CreateRenderTargets();
			DestroyMotionBlurTextures();
			m_pPresentedTexture = nil;
		}
	}

	void Cmd_CreateBufferObject(const CCommandBuffer::SCommand_CreateBufferObject *pCommand)
	{
		const int Index = pCommand->m_BufferIndex;
		if(Index < 0)
		{
			if(pCommand->m_DeletePointer)
				free(pCommand->m_pUploadData);
			return;
		}
		if((size_t)Index >= m_vBufferObjects.size())
			m_vBufferObjects.resize(Index + 1);
		RebuildVertexBuffer(m_vBufferObjects[Index], pCommand->m_pUploadData, pCommand->m_DataSize);
		if(pCommand->m_DeletePointer)
			free(pCommand->m_pUploadData);
	}

	void Cmd_RecreateBufferObject(const CCommandBuffer::SCommand_RecreateBufferObject *pCommand)
	{
		int Index = pCommand->m_BufferIndex;
		if(Index >= 0 && Index < (int)m_vBufferObjects.size())
		{
			FlushFrameAndWait();
			RebuildVertexBuffer(m_vBufferObjects[Index], pCommand->m_pUploadData, pCommand->m_DataSize);
		}
		if(pCommand->m_DeletePointer)
			free(pCommand->m_pUploadData);
	}

	void Cmd_UpdateBufferObject(const CCommandBuffer::SCommand_UpdateBufferObject *pCommand)
	{
		int Index = pCommand->m_BufferIndex;
		if(Index >= 0 && Index < (int)m_vBufferObjects.size() && m_vBufferObjects[Index].m_pBuffer != nil)
		{
			FlushFrameAndWait();
			uint8_t *pDst = (uint8_t *)m_vBufferObjects[Index].m_pBuffer.contents;
			const size_t Offset = (size_t)pCommand->m_pOffset;
			if(pDst != nullptr && pCommand->m_pUploadData != nullptr && Offset + pCommand->m_DataSize <= m_vBufferObjects[Index].m_Size)
			{
				mem_copy(pDst + Offset, pCommand->m_pUploadData, pCommand->m_DataSize);
			}
		}
		if(pCommand->m_DeletePointer)
			free(pCommand->m_pUploadData);
	}

	void Cmd_CopyBufferObject(const CCommandBuffer::SCommand_CopyBufferObject *pCommand)
	{
		int WriteIndex = pCommand->m_WriteBufferIndex;
		int ReadIndex = pCommand->m_ReadBufferIndex;
		if(WriteIndex < 0 || ReadIndex < 0 || WriteIndex >= (int)m_vBufferObjects.size() || ReadIndex >= (int)m_vBufferObjects.size())
			return;
		if(m_vBufferObjects[WriteIndex].m_pBuffer == nil || m_vBufferObjects[ReadIndex].m_pBuffer == nil)
			return;
		FlushFrameAndWait();
		id<MTLCommandBuffer> pCommandBuffer = [m_pCommandQueue commandBuffer];
		id<MTLBlitCommandEncoder> pBlit = [pCommandBuffer blitCommandEncoder];
		[pBlit copyFromBuffer:m_vBufferObjects[ReadIndex].m_pBuffer sourceOffset:pCommand->m_ReadOffset toBuffer:m_vBufferObjects[WriteIndex].m_pBuffer destinationOffset:pCommand->m_WriteOffset size:pCommand->m_CopySize];
		[pBlit endEncoding];
		WaitForCommandBuffer(pCommandBuffer);
	}

	void Cmd_DeleteBufferObject(const CCommandBuffer::SCommand_DeleteBufferObject *pCommand)
	{
		int Index = pCommand->m_BufferIndex;
		if(Index >= 0 && Index < (int)m_vBufferObjects.size())
		{
			FlushFrameAndWait();
			if(m_vBufferObjects[Index].m_pBuffer != nil)
			{
				[m_vBufferObjects[Index].m_pBuffer release];
				m_vBufferObjects[Index].m_pBuffer = nil;
			}
			if(m_pBufferMemoryUsage != nullptr && m_vBufferObjects[Index].m_Size > 0)
			{
				m_pBufferMemoryUsage->store(m_pBufferMemoryUsage->load(std::memory_order_relaxed) - m_vBufferObjects[Index].m_Size, std::memory_order_relaxed);
			}
			m_vBufferObjects[Index].m_Size = 0;
		}
	}

	void Cmd_CreateBufferContainer(const CCommandBuffer::SCommand_CreateBufferContainer *pCommand)
	{
		const int Index = pCommand->m_BufferContainerIndex;
		if(Index < 0)
			return;
		if((size_t)Index >= m_vBufferContainers.size())
			m_vBufferContainers.resize(Index + 1);
		SBufferContainer &Container = m_vBufferContainers[Index];
		Container.m_Valid = true;
		Container.m_Stride = pCommand->m_Stride;
		Container.m_VertBufferBindingIndex = pCommand->m_VertBufferBindingIndex;
	}

	void Cmd_UpdateBufferContainer(const CCommandBuffer::SCommand_UpdateBufferContainer *pCommand)
	{
		const int Index = pCommand->m_BufferContainerIndex;
		if(Index < 0 || Index >= (int)m_vBufferContainers.size())
			return;
		SBufferContainer &Container = m_vBufferContainers[Index];
		Container.m_Valid = true;
		Container.m_Stride = pCommand->m_Stride;
		Container.m_VertBufferBindingIndex = pCommand->m_VertBufferBindingIndex;
	}

	void Cmd_DeleteBufferContainer(const CCommandBuffer::SCommand_DeleteBufferContainer *pCommand)
	{
		const int Index = pCommand->m_BufferContainerIndex;
		if(Index < 0 || Index >= (int)m_vBufferContainers.size())
			return;
		SBufferContainer &Container = m_vBufferContainers[Index];
		if(pCommand->m_DestroyAllBO)
		{
			const int BufferIndex = Container.m_VertBufferBindingIndex;
			if(BufferIndex >= 0 && BufferIndex < (int)m_vBufferObjects.size())
			{
				FlushFrameAndWait();
				if(m_vBufferObjects[BufferIndex].m_pBuffer != nil)
				{
					[m_vBufferObjects[BufferIndex].m_pBuffer release];
					m_vBufferObjects[BufferIndex].m_pBuffer = nil;
				}
				if(m_pBufferMemoryUsage != nullptr && m_vBufferObjects[BufferIndex].m_Size > 0)
					m_pBufferMemoryUsage->store(m_pBufferMemoryUsage->load(std::memory_order_relaxed) - m_vBufferObjects[BufferIndex].m_Size, std::memory_order_relaxed);
				m_vBufferObjects[BufferIndex].m_Size = 0;
			}
		}
		Container.m_Valid = false;
		Container.m_VertBufferBindingIndex = -1;
	}

	void Cmd_IndicesRequiredNumNotify(const CCommandBuffer::SCommand_IndicesRequiredNumNotify *pCommand)
	{
		if(pCommand->m_RequiredIndicesNum > m_IndexCapacity)
		{
			FlushFrameAndWait();
			EnsureIndexCapacity(pCommand->m_RequiredIndicesNum);
		}
	}

	void DrawQuadIndexed(uint32_t IndexCount, size_t IndexByteOffset)
	{
		if(m_pIndexBuffer == nil || IndexCount == 0)
			return;
		[m_pEncoder drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:IndexCount indexType:MTLIndexTypeUInt32 indexBuffer:m_pIndexBuffer indexBufferOffset:IndexByteOffset];
	}

	void Cmd_Render(const CCommandBuffer::SCommand_Render *pCommand)
	{
		if(pCommand->m_PrimType == EPrimitiveType::QUADS && pCommand->m_PrimCount > 0 && !PrepareIndexCapacity(pCommand->m_PrimCount * 6))
			return;
		const bool Textured = IsTexturedState(pCommand->m_State);
		const int Program = Textured ? P_PRIM_TEX : P_PRIM_COLOR;
		BeginDraw(pCommand->m_State, Program);
		if(m_pEncoder == nil)
			return;

		MetalUniforms Uniforms = {};
		ComputePosMatrix(pCommand->m_State, Uniforms);
		Uniforms.m_aVertexColor[0] = Uniforms.m_aVertexColor[1] = Uniforms.m_aVertexColor[2] = Uniforms.m_aVertexColor[3] = 1.0f;
		Uniforms.m_aExtra[3] = 1.0f;
		BindUniforms(Uniforms, true);

		if(Textured)
			BindTexture2D(GetTexture2D(pCommand->m_State.m_Texture), SamplerForWrap(pCommand->m_State.m_WrapMode));

		int Count = 0;
		MTLPrimitiveType MetalPrimType = MTLPrimitiveTypeTriangle;
		switch(pCommand->m_PrimType)
		{
		case EPrimitiveType::LINES:
			Count = pCommand->m_PrimCount * 2;
			MetalPrimType = MTLPrimitiveTypeLine;
			break;
		case EPrimitiveType::TRIANGLES:
			Count = pCommand->m_PrimCount * 3;
			MetalPrimType = MTLPrimitiveTypeTriangle;
			break;
		case EPrimitiveType::QUADS:
			Count = pCommand->m_PrimCount * 4;
			MetalPrimType = MTLPrimitiveTypeTriangle;
			break;
		default:
			return;
		}
		if(Count == 0)
			return;

		id<MTLBuffer> pVertexBuffer = CreateTempBuffer(pCommand->m_pVertices, (size_t)Count * sizeof(CCommandBuffer::SVertex));
		if(pVertexBuffer == nil)
			return;
		[m_pEncoder setVertexBuffer:pVertexBuffer offset:0 atIndex:0];

		if(pCommand->m_PrimType == EPrimitiveType::QUADS)
		{
			DrawQuadIndexed(pCommand->m_PrimCount * 6, 0);
		}
		else
		{
			[m_pEncoder drawPrimitives:MetalPrimType vertexStart:0 vertexCount:(NSUInteger)Count];
		}
	}

	void Cmd_RenderTex3D(const CCommandBuffer::SCommand_RenderTex3D *pCommand)
	{
		if(pCommand->m_PrimType == EPrimitiveType::QUADS && pCommand->m_PrimCount > 0 && !PrepareIndexCapacity(pCommand->m_PrimCount * 6))
			return;
		const bool Textured = IsTexturedState(pCommand->m_State);
		const int Program = Textured ? P_TEX3D_TEX : P_TEX3D_COLOR;
		BeginDraw(pCommand->m_State, Program);
		if(m_pEncoder == nil)
			return;

		MetalUniforms Uniforms = {};
		ComputePosMatrix(pCommand->m_State, Uniforms);
		[m_pEncoder setVertexBytes:&Uniforms length:sizeof(MetalUniforms) atIndex:1];

		if(Textured)
		{
			[m_pEncoder setFragmentTexture:GetTextureArray(pCommand->m_State.m_Texture) atIndex:0];
			[m_pEncoder setFragmentSamplerState:m_pSamplerClamp atIndex:0];
		}

		int Count = 0;
		MTLPrimitiveType MetalPrimType = MTLPrimitiveTypeTriangle;
		switch(pCommand->m_PrimType)
		{
		case EPrimitiveType::LINES:
			Count = pCommand->m_PrimCount * 2;
			MetalPrimType = MTLPrimitiveTypeLine;
			break;
		case EPrimitiveType::TRIANGLES:
			Count = pCommand->m_PrimCount * 3;
			MetalPrimType = MTLPrimitiveTypeTriangle;
			break;
		case EPrimitiveType::QUADS:
			Count = pCommand->m_PrimCount * 4;
			MetalPrimType = MTLPrimitiveTypeTriangle;
			break;
		default:
			return;
		}
		if(Count == 0)
			return;

		id<MTLBuffer> pVertexBuffer = CreateTempBuffer(pCommand->m_pVertices, (size_t)Count * sizeof(CCommandBuffer::SVertexTex3DStream));
		if(pVertexBuffer == nil)
			return;
		[m_pEncoder setVertexBuffer:pVertexBuffer offset:0 atIndex:0];

		if(pCommand->m_PrimType == EPrimitiveType::QUADS)
		{
			DrawQuadIndexed(pCommand->m_PrimCount * 6, 0);
		}
		else
		{
			[m_pEncoder drawPrimitives:MetalPrimType vertexStart:0 vertexCount:(NSUInteger)Count];
		}
	}

	void Cmd_RenderTileLayer(const CCommandBuffer::SCommand_RenderTileLayer *pCommand)
	{
		const int Index = pCommand->m_BufferContainerIndex;
		if(Index < 0 || Index >= (int)m_vBufferContainers.size())
			return;
		const SBufferContainer &Container = m_vBufferContainers[Index];
		id<MTLBuffer> pVertexBuffer = GetContainerBuffer(Container);
		if(pVertexBuffer == nil || pCommand->m_IndicesDrawNum == 0)
			return;

		uint32_t RequiredIndices = 0;
		for(int i = 0; i < pCommand->m_IndicesDrawNum; ++i)
		{
			const uint32_t StartIndex = (uint32_t)((uintptr_t)pCommand->m_pIndicesOffsets[i] / sizeof(uint32_t));
			RequiredIndices = std::max(RequiredIndices, StartIndex + pCommand->m_pDrawCount[i]);
		}
		if(RequiredIndices > 0 && !PrepareIndexCapacity(RequiredIndices))
			return;

		const bool Textured = IsTexturedState(pCommand->m_State);
		BeginDraw(pCommand->m_State, Textured ? P_TILE_TEX : P_TILE_COLOR);
		if(m_pEncoder == nil)
			return;

		MetalUniforms Uniforms = {};
		ComputePosMatrix(pCommand->m_State, Uniforms);
		Uniforms.m_aColor[0] = pCommand->m_Color.r;
		Uniforms.m_aColor[1] = pCommand->m_Color.g;
		Uniforms.m_aColor[2] = pCommand->m_Color.b;
		Uniforms.m_aColor[3] = pCommand->m_Color.a;
		Uniforms.m_aExtra2[2] = 1.0f;
		Uniforms.m_aExtra2[3] = 1.0f;
		BindUniforms(Uniforms, true);

		if(Textured)
		{
			[m_pEncoder setFragmentTexture:GetTextureArray(pCommand->m_State.m_Texture) atIndex:0];
			[m_pEncoder setFragmentSamplerState:m_pSamplerClamp atIndex:0];
		}
		[m_pEncoder setVertexBuffer:pVertexBuffer offset:0 atIndex:0];

		for(int i = 0; i < pCommand->m_IndicesDrawNum; ++i)
		{
			const uint32_t DrawCount = pCommand->m_pDrawCount[i];
			const size_t ByteOffset = (size_t)pCommand->m_pIndicesOffsets[i];
			DrawQuadIndexed(DrawCount, ByteOffset);
		}
	}

	void Cmd_RenderBorderTile(const CCommandBuffer::SCommand_RenderBorderTile *pCommand)
	{
		const int Index = pCommand->m_BufferContainerIndex;
		if(Index < 0 || Index >= (int)m_vBufferContainers.size())
			return;
		const SBufferContainer &Container = m_vBufferContainers[Index];
		id<MTLBuffer> pVertexBuffer = GetContainerBuffer(Container);
		if(pVertexBuffer == nil)
			return;

		{
			const uint32_t StartIndex = (uint32_t)((uintptr_t)pCommand->m_pIndicesOffset / sizeof(uint32_t));
			if(!PrepareIndexCapacity(StartIndex + pCommand->m_DrawNum * 6))
				return;
		}

		const bool Textured = IsTexturedState(pCommand->m_State);
		BeginDraw(pCommand->m_State, Textured ? P_TILE_TEX : P_TILE_COLOR);
		if(m_pEncoder == nil)
			return;

		MetalUniforms Uniforms = {};
		ComputePosMatrix(pCommand->m_State, Uniforms);
		Uniforms.m_aColor[0] = pCommand->m_Color.r;
		Uniforms.m_aColor[1] = pCommand->m_Color.g;
		Uniforms.m_aColor[2] = pCommand->m_Color.b;
		Uniforms.m_aColor[3] = pCommand->m_Color.a;
		Uniforms.m_aExtra2[0] = pCommand->m_Offset.x;
		Uniforms.m_aExtra2[1] = pCommand->m_Offset.y;
		Uniforms.m_aExtra2[2] = pCommand->m_Scale.x;
		Uniforms.m_aExtra2[3] = pCommand->m_Scale.y;
		Uniforms.m_aMeta[2] = 1.0f;
		BindUniforms(Uniforms, true);

		if(Textured)
		{
			[m_pEncoder setFragmentTexture:GetTextureArray(pCommand->m_State.m_Texture) atIndex:0];
			[m_pEncoder setFragmentSamplerState:m_pSamplerClamp atIndex:0];
		}
		[m_pEncoder setVertexBuffer:pVertexBuffer offset:0 atIndex:0];

		DrawQuadIndexed(pCommand->m_DrawNum * 6, (size_t)pCommand->m_pIndicesOffset);
	}

	void Cmd_RenderQuadLayer(const CCommandBuffer::SCommand_RenderQuadLayer *pCommand, bool Grouped)
	{
		const int Index = pCommand->m_BufferContainerIndex;
		if(Index < 0 || Index >= (int)m_vBufferContainers.size())
			return;
		const SBufferContainer &Container = m_vBufferContainers[Index];
		id<MTLBuffer> pVertexBuffer = GetContainerBuffer(Container);
		if(pVertexBuffer == nil || pCommand->m_QuadNum == 0)
			return;

		{
			const size_t TotalIndices = ((size_t)pCommand->m_QuadOffset + pCommand->m_QuadNum) * 6;
			if(!PrepareIndexCapacity((uint32_t)TotalIndices))
				return;
		}

		const bool Textured = IsTexturedState(pCommand->m_State);
		BeginDraw(pCommand->m_State, Textured ? P_QUAD_TEX : P_QUAD_COLOR);
		if(m_pEncoder == nil)
			return;

		MetalUniforms Uniforms = {};
		ComputePosMatrix(pCommand->m_State, Uniforms);
		[m_pEncoder setVertexBytes:&Uniforms length:sizeof(MetalUniforms) atIndex:1];

		if(Textured)
			BindTexture2D(GetTexture2D(pCommand->m_State.m_Texture), SamplerForWrap(pCommand->m_State.m_WrapMode));
		[m_pEncoder setVertexBuffer:pVertexBuffer offset:0 atIndex:0];

		const int MaxQuadsAtOnce = (int)std::min<size_t>(pCommand->m_QuadNum, 256);
		if(!Grouped)
		{
			size_t QuadsLeft = pCommand->m_QuadNum;
			size_t QuadOffset = 0;
			while(QuadsLeft > 0)
			{
				int ActualQuadCount = (int)std::min<size_t>(QuadsLeft, MaxQuadsAtOnce);
				float aColors[256][4];
				float aOffsets[256][2];
				float aRotations[256];
				for(int i = 0; i < ActualQuadCount; ++i)
				{
					const SQuadRenderInfo &Info = pCommand->m_pQuadInfo[QuadOffset + i];
					aColors[i][0] = Info.m_Color.r;
					aColors[i][1] = Info.m_Color.g;
					aColors[i][2] = Info.m_Color.b;
					aColors[i][3] = Info.m_Color.a;
					aOffsets[i][0] = Info.m_Offsets.x;
					aOffsets[i][1] = Info.m_Offsets.y;
					aRotations[i] = Info.m_Rotation;
				}
				Uniforms.m_aMeta[0] = (float)(QuadOffset + (size_t)pCommand->m_QuadOffset);
				Uniforms.m_aMeta[1] = 0.0f;
				[m_pEncoder setVertexBytes:&Uniforms length:sizeof(MetalUniforms) atIndex:1];
				[m_pEncoder setVertexBytes:aOffsets length:(NSUInteger)ActualQuadCount * 2 * sizeof(float) atIndex:2];
				[m_pEncoder setVertexBytes:aRotations length:(NSUInteger)ActualQuadCount * sizeof(float) atIndex:3];
				[m_pEncoder setFragmentBytes:aColors length:(NSUInteger)ActualQuadCount * 4 * sizeof(float) atIndex:0];

				const size_t IndexOffset = (QuadOffset + (size_t)pCommand->m_QuadOffset) * 6 * sizeof(uint32_t);
				DrawQuadIndexed((uint32_t)ActualQuadCount * 6, IndexOffset);

				QuadsLeft -= (size_t)ActualQuadCount;
				QuadOffset += (size_t)ActualQuadCount;
			}
		}
		else
		{
			float aColors[4] = {pCommand->m_pQuadInfo[0].m_Color.r, pCommand->m_pQuadInfo[0].m_Color.g, pCommand->m_pQuadInfo[0].m_Color.b, pCommand->m_pQuadInfo[0].m_Color.a};
			float aOffsets[2] = {pCommand->m_pQuadInfo[0].m_Offsets.x, pCommand->m_pQuadInfo[0].m_Offsets.y};
			float aRotation[1] = {pCommand->m_pQuadInfo[0].m_Rotation};
			Uniforms.m_aMeta[0] = 0.0f;
			Uniforms.m_aMeta[1] = 1.0f;
			[m_pEncoder setVertexBytes:&Uniforms length:sizeof(MetalUniforms) atIndex:1];
			[m_pEncoder setVertexBytes:aOffsets length:sizeof(aOffsets) atIndex:2];
			[m_pEncoder setVertexBytes:aRotation length:sizeof(aRotation) atIndex:3];
			[m_pEncoder setFragmentBytes:aColors length:sizeof(aColors) atIndex:0];

			const size_t IndexOffset = (size_t)pCommand->m_QuadOffset * 6 * sizeof(uint32_t);
			DrawQuadIndexed((uint32_t)pCommand->m_QuadNum * 6, IndexOffset);
		}
	}

	void Cmd_RenderText(const CCommandBuffer::SCommand_RenderText *pCommand)
	{
		if(pCommand->m_DrawNum == 0)
			return;
		const int Index = pCommand->m_BufferContainerIndex;
		if(Index < 0 || Index >= (int)m_vBufferContainers.size())
			return;
		const SBufferContainer &Container = m_vBufferContainers[Index];
		id<MTLBuffer> pVertexBuffer = GetContainerBuffer(Container);
		if(pVertexBuffer == nil)
			return;

		if(!PrepareIndexCapacity((uint32_t)pCommand->m_DrawNum))
			return;

		BeginDraw(pCommand->m_State, P_TEXT);
		if(m_pEncoder == nil)
			return;

		MetalUniforms Uniforms = {};
		ComputePosMatrix(pCommand->m_State, Uniforms);
		Uniforms.m_aExtra[3] = (float)pCommand->m_TextureSize;
		Uniforms.m_aTextColor[0] = pCommand->m_TextColor.r;
		Uniforms.m_aTextColor[1] = pCommand->m_TextColor.g;
		Uniforms.m_aTextColor[2] = pCommand->m_TextColor.b;
		Uniforms.m_aTextColor[3] = pCommand->m_TextColor.a;
		Uniforms.m_aOutlineColor[0] = pCommand->m_TextOutlineColor.r;
		Uniforms.m_aOutlineColor[1] = pCommand->m_TextOutlineColor.g;
		Uniforms.m_aOutlineColor[2] = pCommand->m_TextOutlineColor.b;
		Uniforms.m_aOutlineColor[3] = pCommand->m_TextOutlineColor.a;
		BindUniforms(Uniforms, true);

		[m_pEncoder setFragmentTexture:GetTexture2D(pCommand->m_TextTextureIndex) atIndex:0];
		[m_pEncoder setFragmentTexture:GetTexture2D(pCommand->m_TextOutlineTextureIndex) atIndex:1];
		[m_pEncoder setFragmentSamplerState:SamplerForWrap(pCommand->m_State.m_WrapMode) atIndex:0];
		[m_pEncoder setVertexBuffer:pVertexBuffer offset:0 atIndex:0];

		DrawQuadIndexed((uint32_t)pCommand->m_DrawNum, 0);
	}

	void Cmd_RenderQuadContainer(const CCommandBuffer::SCommand_RenderQuadContainer *pCommand)
	{
		if(pCommand->m_DrawNum == 0)
			return;
		const int Index = pCommand->m_BufferContainerIndex;
		if(Index < 0 || Index >= (int)m_vBufferContainers.size())
			return;
		const SBufferContainer &Container = m_vBufferContainers[Index];
		id<MTLBuffer> pVertexBuffer = GetContainerBuffer(Container);
		if(pVertexBuffer == nil)
			return;

		if(!PrepareIndexCapacity((uint32_t)((uintptr_t)pCommand->m_pOffset / sizeof(uint32_t)) + (uint32_t)pCommand->m_DrawNum))
			return;

		const bool Textured = IsTexturedState(pCommand->m_State);
		BeginDraw(pCommand->m_State, Textured ? P_PRIM_TEX : P_PRIM_COLOR);
		if(m_pEncoder == nil)
			return;

		MetalUniforms Uniforms = {};
		ComputePosMatrix(pCommand->m_State, Uniforms);
		Uniforms.m_aVertexColor[0] = Uniforms.m_aVertexColor[1] = Uniforms.m_aVertexColor[2] = Uniforms.m_aVertexColor[3] = 1.0f;
		Uniforms.m_aExtra[3] = 1.0f;
		BindUniforms(Uniforms, true);

		if(Textured)
			BindTexture2D(GetTexture2D(pCommand->m_State.m_Texture), SamplerForWrap(pCommand->m_State.m_WrapMode));
		[m_pEncoder setVertexBuffer:pVertexBuffer offset:0 atIndex:0];

		DrawQuadIndexed(pCommand->m_DrawNum, (size_t)pCommand->m_pOffset);
	}

	void Cmd_RenderQuadContainerEx(const CCommandBuffer::SCommand_RenderQuadContainerEx *pCommand)
	{
		if(pCommand->m_DrawNum == 0)
			return;
		const int Index = pCommand->m_BufferContainerIndex;
		if(Index < 0 || Index >= (int)m_vBufferContainers.size())
			return;
		const SBufferContainer &Container = m_vBufferContainers[Index];
		id<MTLBuffer> pVertexBuffer = GetContainerBuffer(Container);
		if(pVertexBuffer == nil)
			return;

		if(!PrepareIndexCapacity((uint32_t)((uintptr_t)pCommand->m_pOffset / sizeof(uint32_t)) + (uint32_t)pCommand->m_DrawNum))
			return;

		const bool Textured = IsTexturedState(pCommand->m_State);
		BeginDraw(pCommand->m_State, Textured ? P_PRIM_TEX : P_PRIM_COLOR);
		if(m_pEncoder == nil)
			return;

		MetalUniforms Uniforms = {};
		ComputePosMatrix(pCommand->m_State, Uniforms);
		Uniforms.m_aVertexColor[0] = pCommand->m_VertexColor.r;
		Uniforms.m_aVertexColor[1] = pCommand->m_VertexColor.g;
		Uniforms.m_aVertexColor[2] = pCommand->m_VertexColor.b;
		Uniforms.m_aVertexColor[3] = pCommand->m_VertexColor.a;
		Uniforms.m_aExtra[0] = pCommand->m_Center.x;
		Uniforms.m_aExtra[1] = pCommand->m_Center.y;
		Uniforms.m_aExtra[2] = pCommand->m_Rotation;
		Uniforms.m_aExtra[3] = 1.0f;
		BindUniforms(Uniforms, true);

		if(Textured)
			BindTexture2D(GetTexture2D(pCommand->m_State.m_Texture), SamplerForWrap(pCommand->m_State.m_WrapMode));
		[m_pEncoder setVertexBuffer:pVertexBuffer offset:0 atIndex:0];

		DrawQuadIndexed(pCommand->m_DrawNum, (size_t)pCommand->m_pOffset);
	}

	void Cmd_RenderQuadContainerAsSpriteMultiple(const CCommandBuffer::SCommand_RenderQuadContainerAsSpriteMultiple *pCommand)
	{
		if(pCommand->m_DrawNum == 0 || pCommand->m_DrawCount == 0)
			return;
		const int Index = pCommand->m_BufferContainerIndex;
		if(Index < 0 || Index >= (int)m_vBufferContainers.size())
			return;
		const SBufferContainer &Container = m_vBufferContainers[Index];
		id<MTLBuffer> pVertexBuffer = GetContainerBuffer(Container);
		if(pVertexBuffer == nil)
			return;

		if(!PrepareIndexCapacity((uint32_t)((uintptr_t)pCommand->m_pOffset / sizeof(uint32_t)) + (uint32_t)pCommand->m_DrawNum))
			return;

		BeginDraw(pCommand->m_State, P_SPRITE);
		if(m_pEncoder == nil)
			return;

		MetalUniforms Uniforms = {};
		ComputePosMatrix(pCommand->m_State, Uniforms);
		Uniforms.m_aVertexColor[0] = pCommand->m_VertexColor.r;
		Uniforms.m_aVertexColor[1] = pCommand->m_VertexColor.g;
		Uniforms.m_aVertexColor[2] = pCommand->m_VertexColor.b;
		Uniforms.m_aVertexColor[3] = pCommand->m_VertexColor.a;
		Uniforms.m_aExtra[0] = pCommand->m_Center.x;
		Uniforms.m_aExtra[1] = pCommand->m_Center.y;
		Uniforms.m_aExtra[3] = 1.0f;
		BindUniforms(Uniforms, true);

		const int TextureSlot = IsTexturedState(pCommand->m_State) ? pCommand->m_State.m_Texture : -1;
		BindTexture2D(GetTexture2D(TextureSlot), SamplerForWrap(pCommand->m_State.m_WrapMode));
		[m_pEncoder setVertexBuffer:pVertexBuffer offset:0 atIndex:0];

		const int RSPCount = 256 - 4 - 16 - 8;
		int DrawCount = (int)pCommand->m_DrawCount;
		size_t RenderOffset = 0;
		while(DrawCount > 0)
		{
			int UniformCount = std::min(DrawCount, RSPCount);
			[m_pEncoder setVertexBytes:pCommand->m_pRenderInfo + RenderOffset length:(NSUInteger)UniformCount * sizeof(IGraphics::SRenderSpriteInfo) atIndex:2];
			[m_pEncoder drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:(NSUInteger)pCommand->m_DrawNum indexType:MTLIndexTypeUInt32 indexBuffer:m_pIndexBuffer indexBufferOffset:(size_t)pCommand->m_pOffset instanceCount:(NSUInteger)UniformCount];
			RenderOffset += (size_t)RSPCount;
			DrawCount -= RSPCount;
		}
	}

	void Cmd_Swap(const CCommandBuffer::SCommand_Swap *pCommand)
	{
		PresentFrame();
	}

	void Cmd_VSync(const CCommandBuffer::SCommand_VSync *pCommand)
	{
		// displaySyncEnabled is not available on iOS. V-Sync is always on there.
		if(pCommand->m_pRetOk != nullptr)
			*pCommand->m_pRetOk = m_pMetalLayer != nil;
	}

	void Cmd_MultiSampling(const CCommandBuffer::SCommand_MultiSampling *pCommand)
	{
		FlushFrameAndWait();
		uint32_t Requested = pCommand->m_RequestedMultiSamplingCount;
		int NewSamples = 1;
		bool Ok = false;
		if(Requested <= 1)
		{
			NewSamples = 1;
			Ok = true;
		}
		else
		{
			uint32_t Wanted = std::min<uint32_t>(Requested, 16);
			while(Wanted > 1)
			{
				if([m_pDevice supportsTextureSampleCount:Wanted])
				{
					NewSamples = (int)Wanted;
					Ok = true;
					break;
				}
				Wanted >>= 1;
			}
		}
		if(Ok && NewSamples != m_SampleCount)
		{
			m_SampleCount = NewSamples;
			ReleasePipelines();
			CreateRenderTargets();
			DestroyMotionBlurTextures();
		}
		if(pCommand->m_pRetMultiSamplingCount != nullptr)
			*pCommand->m_pRetMultiSamplingCount = Requested <= 1 ? 0 : (Ok ? (uint32_t)m_SampleCount : 0);
		if(pCommand->m_pRetOk != nullptr)
			*pCommand->m_pRetOk = Ok;
	}

	void Cmd_ReadPixel(const CCommandBuffer::SCommand_TrySwapAndReadPixel *pCommand)
	{
		if(!*pCommand->m_pSwapped)
		{
			PresentFrame();
			*pCommand->m_pSwapped = true;
		}
		if(m_pPresentedTexture == nil)
		{
			*pCommand->m_pColor = ColorRGBA(1.0f, 1.0f, 1.0f, 1.0f);
			return;
		}
		int X = m_ViewportX + std::clamp(pCommand->m_Position.x, 0, std::max(0, m_ViewportWidth - 1));
		int Y = m_ViewportTop + std::clamp(pCommand->m_Position.y, 0, std::max(0, m_ViewportHeight - 1));
		std::vector<uint8_t> vData = ReadTextureRegion(m_pPresentedTexture, X, Y, 1, 1);
		if(vData.size() >= 4)
			*pCommand->m_pColor = ColorRGBA(vData[0] / 255.0f, vData[1] / 255.0f, vData[2] / 255.0f, 1.0f);
		else
			*pCommand->m_pColor = ColorRGBA(1.0f, 1.0f, 1.0f, 1.0f);
	}

	void Cmd_Screenshot(const CCommandBuffer::SCommand_TrySwapAndScreenshot *pCommand)
	{
		if(!*pCommand->m_pSwapped)
		{
			PresentFrame();
			*pCommand->m_pSwapped = true;
		}
		const int Width = m_ViewportWidth;
		const int Height = m_ViewportHeight;
		if(m_pPresentedTexture == nil || Width <= 0 || Height <= 0)
		{
			pCommand->m_pImage->m_Width = 0;
			pCommand->m_pImage->m_Height = 0;
			pCommand->m_pImage->m_Format = CImageInfo::FORMAT_UNDEFINED;
			pCommand->m_pImage->m_pData = nullptr;
			return;
		}
		std::vector<uint8_t> vData = ReadTextureRegion(m_pPresentedTexture, m_ViewportX, m_ViewportTop, Width, Height);
		pCommand->m_pImage->m_Width = Width;
		pCommand->m_pImage->m_Height = Height;
		pCommand->m_pImage->m_Format = CImageInfo::FORMAT_RGBA;
		pCommand->m_pImage->Allocate();
		if(pCommand->m_pImage->m_pData != nullptr && !vData.empty())
		{
			mem_copy(pCommand->m_pImage->m_pData, vData.data(), std::min(vData.size(), pCommand->m_pImage->DataSize()));
			// Screenshots are opaque, like the OpenGL backend forces.
			const size_t PixelCount = (size_t)Width * Height;
			for(size_t i = 0; i < PixelCount; ++i)
				pCommand->m_pImage->m_pData[i * 4 + 3] = 255;
		}
	}

public:
	CCommandProcessorFragment_Metal() :
		m_pDevice(nil),
		m_pCommandQueue(nil),
		m_pMetalLayer(nil),
		m_pRootView(nil),
		m_pMetalView(nil),
		m_pLibrary(nil),
		m_pSamplerRepeat(nil),
		m_pSamplerClamp(nil),
		m_pDummyTexture(nil),
		m_pDummyArrayTexture(nil),
		m_pColorTexture(nil),
		m_pMSAATexture(nil),
		m_pPresentedTexture(nil),
		m_pIndexBuffer(nil),
		m_pFrameCommandBuffer(nil),
		m_pEncoder(nil)
	{
		for(int p = 0; p < P_COUNT; ++p)
			for(int b = 0; b < 3; ++b)
				m_apPipelines[p][b] = nil;
	}

	~CCommandProcessorFragment_Metal() override
	{
		FlushFrameAndWait();
		DestroyAllResources();
		if(m_pMetalView != nil)
		{
			[m_pMetalView removeFromSuperview];
			[m_pMetalView release];
			m_pMetalView = nil;
		}
		if(m_pRootView != nil)
		{
			[m_pRootView release];
			m_pRootView = nil;
		}
		if(m_pCommandQueue != nil)
		{
			[m_pCommandQueue release];
			m_pCommandQueue = nil;
		}
		if(m_pDevice != nil)
		{
			[m_pDevice release];
			m_pDevice = nil;
		}
	}

	ERunCommandReturnTypes RunCommand(const CCommandBuffer::SCommand *pBaseCommand) override
	{
		switch(pBaseCommand->m_Cmd)
		{
		case CMD_PRE_INIT:
			Cmd_PreInit(static_cast<const SCommand_PreInit *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CMD_INIT:
			Cmd_Init(static_cast<const SCommand_Init *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CMD_SHUTDOWN:
			Cmd_Shutdown(static_cast<const SCommand_Shutdown *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CMD_POST_SHUTDOWN:
			Cmd_PostShutdown(static_cast<const SCommand_PostShutdown *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_TEXTURE_CREATE:
			Cmd_Texture_Create(static_cast<const CCommandBuffer::SCommand_Texture_Create *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_TEXTURE_DESTROY:
			Cmd_Texture_Destroy(static_cast<const CCommandBuffer::SCommand_Texture_Destroy *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_TEXT_TEXTURES_CREATE:
			Cmd_TextTextures_Create(static_cast<const CCommandBuffer::SCommand_TextTextures_Create *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_TEXT_TEXTURES_DESTROY:
			Cmd_TextTextures_Destroy(static_cast<const CCommandBuffer::SCommand_TextTextures_Destroy *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_TEXT_TEXTURE_UPDATE:
			Cmd_TextTexture_Update(static_cast<const CCommandBuffer::SCommand_TextTexture_Update *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_TEXTURE_UPDATE:
			Cmd_Texture_Update(static_cast<const CCommandBuffer::SCommand_Texture_Update *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_CLEAR:
			Cmd_Clear(static_cast<const CCommandBuffer::SCommand_Clear *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_RENDER:
			Cmd_Render(static_cast<const CCommandBuffer::SCommand_Render *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_RENDER_TEX3D:
			Cmd_RenderTex3D(static_cast<const CCommandBuffer::SCommand_RenderTex3D *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_CREATE_BUFFER_OBJECT:
			Cmd_CreateBufferObject(static_cast<const CCommandBuffer::SCommand_CreateBufferObject *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_RECREATE_BUFFER_OBJECT:
			Cmd_RecreateBufferObject(static_cast<const CCommandBuffer::SCommand_RecreateBufferObject *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_UPDATE_BUFFER_OBJECT:
			Cmd_UpdateBufferObject(static_cast<const CCommandBuffer::SCommand_UpdateBufferObject *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_COPY_BUFFER_OBJECT:
			Cmd_CopyBufferObject(static_cast<const CCommandBuffer::SCommand_CopyBufferObject *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_DELETE_BUFFER_OBJECT:
			Cmd_DeleteBufferObject(static_cast<const CCommandBuffer::SCommand_DeleteBufferObject *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_CREATE_BUFFER_CONTAINER:
			Cmd_CreateBufferContainer(static_cast<const CCommandBuffer::SCommand_CreateBufferContainer *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_UPDATE_BUFFER_CONTAINER:
			Cmd_UpdateBufferContainer(static_cast<const CCommandBuffer::SCommand_UpdateBufferContainer *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_DELETE_BUFFER_CONTAINER:
			Cmd_DeleteBufferContainer(static_cast<const CCommandBuffer::SCommand_DeleteBufferContainer *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_INDICES_REQUIRED_NUM_NOTIFY:
			Cmd_IndicesRequiredNumNotify(static_cast<const CCommandBuffer::SCommand_IndicesRequiredNumNotify *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_RENDER_TILE_LAYER:
			Cmd_RenderTileLayer(static_cast<const CCommandBuffer::SCommand_RenderTileLayer *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_RENDER_BORDER_TILE:
			Cmd_RenderBorderTile(static_cast<const CCommandBuffer::SCommand_RenderBorderTile *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_RENDER_QUAD_LAYER:
			Cmd_RenderQuadLayer(static_cast<const CCommandBuffer::SCommand_RenderQuadLayer *>(pBaseCommand), false);
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_RENDER_QUAD_LAYER_GROUPED:
			Cmd_RenderQuadLayer(static_cast<const CCommandBuffer::SCommand_RenderQuadLayer *>(pBaseCommand), true);
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_RENDER_TEXT:
			Cmd_RenderText(static_cast<const CCommandBuffer::SCommand_RenderText *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_RENDER_QUAD_CONTAINER:
			Cmd_RenderQuadContainer(static_cast<const CCommandBuffer::SCommand_RenderQuadContainer *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_RENDER_QUAD_CONTAINER_EX:
			Cmd_RenderQuadContainerEx(static_cast<const CCommandBuffer::SCommand_RenderQuadContainerEx *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_RENDER_QUAD_CONTAINER_SPRITE_MULTIPLE:
			Cmd_RenderQuadContainerAsSpriteMultiple(static_cast<const CCommandBuffer::SCommand_RenderQuadContainerAsSpriteMultiple *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_SWAP:
			Cmd_Swap(static_cast<const CCommandBuffer::SCommand_Swap *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_VSYNC:
			Cmd_VSync(static_cast<const CCommandBuffer::SCommand_VSync *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_MULTISAMPLING:
			Cmd_MultiSampling(static_cast<const CCommandBuffer::SCommand_MultiSampling *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_TRY_SWAP_AND_READ_PIXEL:
			Cmd_ReadPixel(static_cast<const CCommandBuffer::SCommand_TrySwapAndReadPixel *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_TRY_SWAP_AND_SCREENSHOT:
			Cmd_Screenshot(static_cast<const CCommandBuffer::SCommand_TrySwapAndScreenshot *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		case CCommandBuffer::CMD_UPDATE_VIEWPORT:
			Cmd_Update_Viewport(static_cast<const CCommandBuffer::SCommand_Update_Viewport *>(pBaseCommand));
			return RUN_COMMAND_COMMAND_HANDLED;
		default:
			return RUN_COMMAND_COMMAND_UNHANDLED;
		}
	}

	void StartCommands(size_t CommandCount, size_t EstimatedRenderCallCount) override
	{
	}

	void EndCommands() override
	{
		// Finish any pending frame command so that resource uploads/deletes are safe.
		CommitFrameCommand();
	}

	void ErroneousCleanup() override
	{
		FlushFrameAndWait();
	}
};

bool MetalBackendAvailable()
{
	static const bool s_Available = []() {
		@autoreleasepool
		{
			id<MTLDevice> pDevice = MTLCreateSystemDefaultDevice();
			return pDevice != nil;
		}
	}();
	return s_Available;
}

void MetalBackendGetDrawableSize(SDL_Window *pWindow, int *pWidth, int *pHeight)
{
	*pWidth = 0;
	*pHeight = 0;
	if(pWindow == nullptr)
		return;
	SDL_SysWMinfo Info;
	SDL_VERSION(&Info.version);
	if(SDL_GetWindowWMInfo(pWindow, &Info) == SDL_TRUE)
	{
		UIWindow *pUiWindow = Info.info.uikit.window;
		UIView *pView = pUiWindow.rootViewController.view;
		if(pView != nil)
		{
			const CGFloat Scale = MetalScaleForView(pView);
			*pWidth = (int)std::ceil(pView.bounds.size.width * Scale);
			*pHeight = (int)std::ceil(pView.bounds.size.height * Scale);
		}
	}
	if(*pWidth <= 0 || *pHeight <= 0)
		SDL_GetWindowSize(pWindow, pWidth, pHeight);
}

CCommandProcessorFragment_GLBase *CreateMetalCommandProcessorFragment()
{
	return new CCommandProcessorFragment_Metal();
}

const char *MetalBackendGetLastError()
{
	return g_aMetalLastError;
}

void MetalBackendShowInitError(const char *pMessage)
{
	NSString *pText = [NSString stringWithUTF8String:(pMessage != nullptr && pMessage[0] != '\0') ? pMessage : "Unknown Metal error"];
	if(pText == nil)
		pText = @"Unknown Metal error";
	dispatch_async(dispatch_get_main_queue(), ^{
		static bool s_Shown = false;
		if(s_Shown)
			return;
		UIViewController *pController = nil;
		for(UIWindow *pWindow in [UIApplication sharedApplication].windows)
		{
			if(pWindow.isKeyWindow && pWindow.rootViewController != nil)
			{
				pController = pWindow.rootViewController;
				break;
			}
		}
		if(pController == nil)
			return;
		s_Shown = true;
		UIAlertController *pAlert = [UIAlertController alertControllerWithTitle:@"Metal error" message:[NSString stringWithFormat:@"Metal renderer failed to start.\n\n%@\n\nSwitched to GLES renderer.", pText] preferredStyle:UIAlertControllerStyleAlert];
		[pAlert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
		[pController presentViewController:pAlert animated:YES completion:nil];
	});
}

#endif
