#include "PresetRuntime.h"
#include "PresetRuntimeState.h"
#include "RendererLock.h"
#include "Scaleform.h"
#include "TextureRegistration.h"

namespace openrm::presets
{
	namespace
	{
		void set_string(RE::GFxMovieView* a_movie, RE::GFxValue& a_target, const char* a_key, const std::string& a_value)
		{
			RE::GFxValue v;
			a_movie->CreateString(&v, a_value.c_str());
			a_target.SetMember(a_key, v);
		}

		void set_number(RE::GFxValue& a_target, const char* a_key, double a_value)
		{
			RE::GFxValue v(a_value);
			a_target.SetMember(a_key, v);
		}

		void set_bool(RE::GFxValue& a_target, const char* a_key, bool a_value)
		{
			RE::GFxValue v(a_value);
			a_target.SetMember(a_key, v);
		}

		void image_reply(RE::GFxMovieView* a_movie, const RenderRequest& a_request, const std::string& a_url)
		{
			if (a_request.serial != Runtime::GetSingleton()->Serial()) {
				return;
			}
			RE::GFxValue reply;
			a_movie->CreateObject(&reply);
			set_number(reply, "token", a_request.token);
			set_string(a_movie, reply, "url", a_url);
			set_string(a_movie, reply, "error", a_request.error);
			set_string(a_movie, reply, "warning", a_request.warning);
			a_movie->SetVariable("_root.ormPresetImageReply", reply);
		}

		void view_error_reply(RE::GFxMovieView* a_movie, const RenderRequest& a_request)
		{
			RE::GFxValue reply;
			a_movie->CreateObject(&reply);
			set_number(reply, "token", a_request.token);
			set_string(a_movie, reply, "error", a_request.error);
			a_movie->SetVariable("_root.ormPresetViewError", reply);
		}

		void context_reply(RE::GFxMovieView* a_movie, const DescriptionResult& a_result)
		{
			const auto&  description = a_result.description;
			RE::GFxValue reply;
			RE::GFxValue contexts;
			a_movie->CreateObject(&reply);
			a_movie->CreateArray(&contexts);
			for (const auto& c : description.contexts) {
				RE::GFxValue entry;
				a_movie->CreateObject(&entry);
				set_number(entry, "race", c.value.race);
				set_number(entry, "sex", c.value.sex);
				set_string(a_movie, entry, "label", c.label);
				contexts.PushBack(entry);
			}
			set_number(reply, "token", a_result.token);
			reply.SetMember("contexts", contexts);
			set_bool(reply, "inferred", description.inference.inferred);
			set_string(a_movie, reply, "error", description.error);
			set_string(a_movie, reply, "warning", description.warning);
			set_number(reply, "missingParts", static_cast<double>(description.inference.missingParts));
			a_movie->SetVariable("_root.ormPresetContextReply", reply);
		}

		bool valid_token(double a_token) { return std::isfinite(a_token) && a_token > 0; }

		class Describe final : public RE::GFxFunctionHandler
		{
			void Call(Params& a_params) override
			{
				if (a_params.argCount != 2 || !a_params.args[0].IsString() || !a_params.args[1].IsNumber()) {
					return;
				}
				const auto token = a_params.args[1].GetNumber();
				if (!valid_token(token)) {
					return;
				}
				Runtime::GetSingleton()->RequestDescription(a_params.args[0].GetString(), token);
			}
		};

		class Render final : public RE::GFxFunctionHandler
		{
			void Call(Params& a_params) override
			{
				if (a_params.argCount != 4 || !a_params.args[0].IsString() || !a_params.args[1].IsNumber() || !a_params.args[2].IsNumber() || !a_params.args[3].IsNumber()) {
					return;
				}
				const auto race = a_params.args[1].GetNumber();
				const auto sex = a_params.args[2].GetNumber();
				const auto token = a_params.args[3].GetNumber();
				if (!std::isfinite(race) || race <= 0 || race > std::numeric_limits<std::uint32_t>::max() || std::floor(race) != race || (sex != 0 && sex != 1) || !valid_token(token)) {
					return;
				}
				Runtime::GetSingleton()->RequestRender(a_params.args[0].GetString(), { static_cast<std::uint32_t>(race), static_cast<std::uint8_t>(sex) }, token);
			}
		};

		class Close final : public RE::GFxFunctionHandler
		{
			void Call(Params&) override { ResetRuntime(); }
		};

		class Refresh final : public RE::GFxFunctionHandler
		{
			void Call(Params&) override { ResetRuntime(true); }
		};

		class Cancel final : public RE::GFxFunctionHandler
		{
			void Call(Params&) override { Runtime::GetSingleton()->CancelRequest(); }
		};

		class Prefetch final : public RE::GFxFunctionHandler
		{
			void Call(Params& a_params) override
			{
				std::vector<std::string> paths;
				if (a_params.argCount == 1 && a_params.args[0].IsArray()) {
					const auto count = std::min(a_params.args[0].GetArraySize(), Runtime::PREFETCH_QUEUE_LIMIT);
					for (std::uint32_t i = 0; i < count; ++i) {
						RE::GFxValue path;
						if (a_params.args[0].GetElement(i, &path) && path.IsString()) {
							paths.emplace_back(path.GetString());
						}
					}
				}
				Runtime::GetSingleton()->SetPrefetchQueue(std::move(paths));
			}
		};

		class View final : public RE::GFxFunctionHandler
		{
			static constexpr std::uint32_t ARGUMENTS = 7;

			void Call(Params& a_params) override
			{
				if (a_params.argCount != ARGUMENTS) {
					return;
				}
				for (std::uint32_t i = 0; i < ARGUMENTS; ++i) {
					if (!a_params.args[i].IsNumber()) {
						return;
					}
				}
				const auto token = a_params.args[0].GetNumber();
				const auto head = a_params.args[1].GetNumber();
				if (!valid_token(token) || (head != 0 && head != 1)) {
					return;
				}
				const SculptView camera{ head == 1, static_cast<float>(a_params.args[2].GetNumber()), static_cast<float>(a_params.args[3].GetNumber()), static_cast<float>(a_params.args[4].GetNumber()), static_cast<float>(a_params.args[5].GetNumber()), static_cast<float>(a_params.args[6].GetNumber()) };
				Runtime::GetSingleton()->SetView(token, camera);
			}
		};
	}

	void Runtime::NoteUserRequest(std::uint64_t a_serial)
	{
		userInFlight = a_serial;
		lastUserActivity = std::chrono::steady_clock::now();
	}

	void Runtime::RequestDescription(std::string a_path, double a_token)
	{
		const auto sequence = ++serial;
		NoteUserRequest(sequence);
		DescribeAsync(std::move(a_path), a_token, sequence);
	}

	void Runtime::RequestRender(std::string a_path, Context a_context, double a_token)
	{
		RenderRequest request;
		request.path = std::move(a_path);
		request.serial = ++serial;
		NoteUserRequest(request.serial);
		request.token = a_token;
		request.context = a_context;
		OnEngine(request, "request", [this, request] {
			if (prepared && prepared->path == request.path) {
				StartRender(request, prepared->value);
			} else {
				DescribeAsync(request.path, request.token, request.serial, request.context);
			}
		});
	}

	void Runtime::CancelRequest()
	{
		++serial;
		userInFlight = 0;
		lastUserActivity = std::chrono::steady_clock::now();
	}

	void Runtime::SetView(double a_token, const SculptView& a_camera)
	{
		lastUserActivity = std::chrono::steady_clock::now();
		if (!a_camera.Valid()) {
			return;
		}
		std::scoped_lock guard(resultMutex);
		requestedView = ViewRequest{ serial.load(), a_token, a_camera };
	}

	std::expected<void, std::string> Runtime::RegisterDisplay()
	{
		if (display) {
			return {};
		}
		const auto manager = RE::BSScaleformManager::GetSingleton();
		const auto loader = manager ? manager->imageLoader.get() : nullptr;
		if (!loader) {
			return std::unexpected("Scaleform image loader unavailable");
		}
		auto texture = LoadGeneratedTexture(session + "-0", false);
		if (!texture) {
			return std::unexpected(std::move(texture.error()));
		}
		auto external = texture::MakeExternal();
		if (!texture::Attach(*external, texture->get(), loader->textures)) {
			return std::unexpected("Preview texture registration failed");
		}
		const auto             view = reinterpret_cast<ID3D11ShaderResourceView*>((*texture)->rendererTexture->resourceView);
		ComPtr<ID3D11Resource> resource;
		view->GetResource(&resource);
		ComPtr<ID3D11Texture2D> target;
		openrm::cdx::Checked(resource.As(&target), "Preview display texture");
		const auto url = "img://" + std::string((*texture)->name.c_str());
		display = new DisplayImage{ std::move(*texture), std::move(external), std::move(target), url };
		return {};
	}

	void Runtime::Display(RE::GFxMovieView* a_movie)
	{
		PumpEngine();
		KickPrefetch();
		if (live && live->serial != serial) {
			live.reset();
		}
		std::optional<RenderRequest>     result;
		std::optional<DescriptionResult> description;
		std::optional<FrameResult>       rendered;
		std::optional<ViewRequest>       view;
		{
			std::unique_lock guard(resultMutex, std::try_to_lock);
			if (!guard.owns_lock()) {
				return;
			}
			result.swap(rendering);
			description.swap(completed);
			rendered.swap(frame);
			if (requestedView && ((result && requestedView->serial == result->serial) || (live && requestedView->serial == live->serial))) {
				view.swap(requestedView);
			}
		}
		if (result && result->serial == serial) {
			if (result->error.empty()) {
				try {
					if (auto registered = RegisterDisplay(); !registered) {
						result->error = std::move(registered.error());
					}
				} catch (const std::exception& e) {
					result->error = e.what();
				}
			}
			if (!result->error.empty()) {
				image_reply(a_movie, *result, "");
			} else {
				RecordFrame(*result, view ? view->camera : SculptView{}, display->target, true);
			}
		}
		if (rendered && rendered->request.serial == serial) {
			auto& request = rendered->request;
			if (request.error.empty() && rendered->commands) {
				std::optional<HRESULT> status;
				{
					const TryRendererLock lock;
					if (lock) {
						const auto context = reinterpret_cast<ID3D11DeviceContext*>(RE::BSGraphics::Renderer::GetRendererDataSingleton()->context);
						status = gpuInFlight ? context->GetData(gpuInFlight.Get(), nullptr, 0, D3D11_ASYNC_GETDATA_DONOTFLUSH) : S_OK;
						if (*status == S_OK) {
							context->ExecuteCommandList(rendered->commands.Get(), TRUE);
							gpuInFlight = rendered->finished;
						}
					}
				}
				if (status == S_OK) {
					if (rendered->first) {
						live = request;
						image_reply(a_movie, request, display->url);
					}
				} else if (!status || *status == S_FALSE) {
					std::scoped_lock guard(resultMutex);
					if (!frame && request.serial == serial) {
						frame = std::move(rendered);
					}
				} else {
					gpuInFlight.Reset();
					request.error = "Preview GPU submission failed";
					image_reply(a_movie, request, "");
					live.reset();
				}
			} else if (rendered->first) {
				image_reply(a_movie, request, "");
			} else {
				view_error_reply(a_movie, request);
				live.reset();
			}
		}
		if (live && view && live->serial == serial && view->serial == live->serial && view->token == live->token) {
			RecordFrame(*live, view->camera, display->target, false);
		}
		if (rendered && rendered->commands) {
			background.Retire([commands = std::move(rendered->commands)] {});
		}
		if (description && description->serial == serial) {
			context_reply(a_movie, *description);
		}
	}

	void RegisterRuntime(RE::GFxMovieView* a_movie, RE::GFxValue* a_root)
	{
		scaleform::AddFunction<Describe>(a_movie, a_root, "DescribePreset");
		scaleform::AddFunction<Close>(a_movie, a_root, "ClosePresetPreview");
		scaleform::AddFunction<Refresh>(a_movie, a_root, "RefreshPresetPreviews");
		scaleform::AddFunction<Render>(a_movie, a_root, "RenderPresetPreview");
		scaleform::AddFunction<View>(a_movie, a_root, "SetPresetPreviewView");
		scaleform::AddFunction<Cancel>(a_movie, a_root, "CancelPresetPreview");
		scaleform::AddFunction<Prefetch>(a_movie, a_root, "PrefetchPresetPreviews");
	}

	void DisplayRuntime(RE::GFxMovieView* a_movie)
	{
		Runtime::GetSingleton()->Display(a_movie);
	}
}
