#include "PresetActor.h"
#include "NativeModelResource.h"
#include "NativeNPCModel.h"
#include "NativeNPCParts.h"
#include "NativeReferenceFactory.h"
#include "PreviewFormRegistration.h"
#include "PrivateFaceData.h"

#include <utility>

namespace openrm::presets
{
	namespace
	{
		// SkyrimSE+435DBE, has to be registered in the game's CRT
		PreviewActor* exitSubject = nullptr;
		// SkyrimSE+F0752E, queued face nodes are freed after the renderer
		RE::BSTArray<RE::NiPointer<RE::NiAVObject>>* faceQueue = nullptr;

		void pin_face_queue()
		{
			for (const auto& node : *faceQueue) {
				if (node) {
					node->IncRefCount();
				}
			}
		}

		void on_process_exit()
		{
			pin_face_queue();
			SKSE::log::info("Process exit: {} queued face nodes kept", faceQueue->size());
			if (exitSubject) {
				exitSubject->PinForExit();
			}
		}

		void guard_exit(PreviewActor* a_actor)
		{
			if (!exitSubject) {
				exitSubject = a_actor;
				faceQueue = REL::Relocation<decltype(faceQueue)>{ REL::ID(401743) }.get();
				using Register = int(__cdecl*)(void(__cdecl*)());
				const auto runtime = ::GetModuleHandleW(L"ucrtbase.dll");
				const auto add = runtime ? reinterpret_cast<Register>(::GetProcAddress(runtime, "_crt_atexit")) : nullptr;
				if (!add || add(on_process_exit) != 0) {
					SKSE::log::warn("Process exit guard unavailable");
				}
			}
		}

		struct FormRegistry
		{
			std::uint32_t Id(const RE::TESForm& a_form) const { return a_form.formID; }
			bool          Temporary(const RE::TESForm& a_form) const { return (a_form.formFlags & RE::TESForm::RecordFlags::kTemporary) != 0; }
			RE::TESForm*  Lookup(std::uint32_t a_id) const { return RE::TESForm::LookupByID(a_id); }

			std::uint32_t NextId() const
			{
				const auto data = RE::TESDataHandler::GetSingleton();
				return data ? data->GetNextID() : 0;
			}

			void SetId(RE::TESForm& a_form, std::uint32_t a_id) const { a_form.SetFormID(a_id, false); }
			void ClearTemporary(RE::TESForm& a_form) const { a_form.formFlags &= ~RE::TESForm::RecordFlags::kTemporary; }

			void MakeTemporary(RE::TESForm& a_form) const
			{
				// unregister before setting kTemporary
				static REL::Relocation<void (*)(RE::TESForm*)> retire{ REL::ID(14642) };
				retire(&a_form);
			}
		} registry;

		void registration_failure(const char* a_stage, RE::TESForm* a_form, std::uint32_t a_expected)
		{
			SKSE::log::warn("Preset preview {}: expected {:08X}, actual {:08X}, flags {:08X}, registry matches {}",
				a_stage, a_expected, a_form ? a_form->formID : 0, a_form ? a_form->formFlags : 0, a_form && a_expected && registry.Lookup(a_expected) == a_form);
		}
	}

	void PreviewActor::Initialize()
	{
		appearance.Initialize();
		guard_exit(this);
	}

	bool PreviewActor::Isolated() const
	{
		if (faulted || !actor || !base || !baseID || !actorID ||
			!OwnsPreviewRegistration(*base, baseID, registry) || !OwnsPreviewRegistration(*actor, actorID, registry)) {
			return false;
		}
		const auto player = RE::PlayerCharacter::GetSingleton();
		return !actor->IsPlayerRef() &&
		       actor->GetActorBase() == base && (!player || player->GetActorBase() != base) &&
		       base->IsDynamicForm() && actor->IsDynamicForm() && actor->GetParentCell() == nullptr;
	}

	bool PreviewActor::Create(std::string& a_error)
	{
		if (faulted) {
			a_error = "Preview ownership changed; reopen after loading the game";
			return false;
		}
		const auto player = RE::PlayerCharacter::GetSingleton();
		if ((base && player && base == player->GetActorBase()) ||
			(actor && (actor->IsPlayerRef() || actor->GetParentCell() || actor->GetActorBase() != base))) {
			faulted = true;
			a_error = "Preview actor isolation check failed";
			return false;
		}
		const auto factory = RE::IFormFactory::GetConcreteFormFactoryByType<RE::TESNPC>();
		const auto data = RE::TESDataHandler::GetSingleton();
		if (!factory || !data) {
			a_error = "NPC factory unavailable";
			return false;
		}
		if (!base) {
			base = factory->Create();
			if (!base) {
				a_error = "Could not create preview NPC";
				return false;
			}
		}
		if (!ActivatePreviewForm(*base, baseID, registry)) {
			registration_failure("NPC registration failed", base, baseID);
			faulted = true;
			a_error = "Could not register independent preview NPC";
			return false;
		}
		if (!actor) {
			static REL::Relocation<NativeCreateReference> nativeCreate{ REL::ID(19544) };
			auto                                          handle = CreateUnplacedActorHandle(nativeCreate.get());
			auto                                          reference = handle.get();
			const auto                                    character = reference ? reference->As<RE::Actor>() : nullptr;
			if (!character) {
				SKSE::log::warn("Preset preview reference: handle {:08X}, resolved {}, type {}", handle.native_handle(), reference != nullptr, reference ? static_cast<unsigned>(reference->GetFormType()) : 0);
				a_error = "Could not create independent preview reference";
				return false;
			}
			actor.reset(character);
			if (actor->IsPlayerRef() || actor->GetParentCell()) {
				faulted = true;
				a_error = "Native factory did not return an isolated actor";
				return false;
			}
			actor->SetObjectReference(base);
		}
		if (!ActivatePreviewForm(*actor, actorID, registry)) {
			registration_failure("actor registration failed", actor.get(), actorID);
			faulted = true;
			a_error = "Could not register independent preview actor";
			return false;
		}
		if (!Isolated()) {
			faulted = true;
			a_error = "Preview actor isolation check failed";
			return false;
		}
		SKSE::log::debug("Preset preview actor {:08X}, unique NPC {:08X}; no cell/process attachment", actor->formID, base->formID);
		return true;
	}

	void PreviewActor::Detach()
	{
		buildHead = nullptr;
		buildNode = nullptr;
		buildPhase = BuildPhase::kCloneModel;
		// usually released by AIProcess, ours even when isolation failed
		ReleaseModelResource(faceResource, [](void* a_entry) {
			static REL::Relocation<void (*)(void*)> release{ REL::ID(15443) };
			release(a_entry);
		});
		if (!Isolated()) {
			return;
		}
		auto biped = actor->GetActorRuntimeData().biped;
		if (biped) {
			biped->RemoveAllParts();
		}
		actor->Set3D(nullptr, false);
		if (biped) {
			biped->root = nullptr;
		}
	}

	void PreviewActor::PinForExit()
	{
		const auto pin = [](RE::NiRefObject* a_object) {
			if (a_object) {
				a_object->IncRefCount();
			}
		};
		pin(buildNode.get());
		pin(buildHead.get());
		if (actor) {
			pin(actor.get());
			pin(actor->Get3D1(false));
			pin(actor->Get3D1(true));
			pin(actor->GetFaceNodeSkinned());
		}
		SKSE::log::info("Process exit: preset preview nodes pinned (head {}, 3D {})", buildHead != nullptr, actor && actor->Get3D1(false) != nullptr);
		spdlog::default_logger_raw()->flush();
	}

	void PreviewActor::ClearAppearance()
	{
		if (!Isolated()) {
			return;
		}
		Detach();
		appearance.Clear(actor.get());
	}

	void PreviewActor::ReleaseForLoad()
	{
		// called before dynamic forms are reverted
		Close();
		if (actor && base && !baseID && !actorID && !faulted) {
			actor->SetObjectReference(nullptr);
		}
		actor.reset();
		// a retired NPC is outside the form map and survives the revert, reuse it
		if (faulted) {
			base = nullptr;
		}
		baseID = actorID = 0;
		faulted = false;
	}

	void PreviewActor::Close()
	{
		ClearAppearance();
		if (actor && !RetirePreviewForm(*actor, actorID, registry)) {
			registration_failure("actor retirement refused", actor.get(), actorID);
			faulted = true;
		}
		if (base && !RetirePreviewForm(*base, baseID, registry)) {
			registration_failure("NPC retirement refused", base, baseID);
			faulted = true;
		}
	}

	bool PreviewActor::Load(const std::string& a_path, const std::string& a_tint, Context a_context, std::string& a_error)
	{
		if (!appearance.Ready(a_error)) {
			return false;
		}
		const auto race = RE::TESForm::LookupByID<RE::TESRace>(a_context.race);
		if (!race || a_context.sex > 1 || !race->faceRelatedData[a_context.sex]) {
			a_error = "Invalid preview race / sex";
			return false;
		}
		const auto templateOf = [&](RE::TESRace* a_race) -> RE::TESNPC* {
			const auto face = a_race ? a_race->faceRelatedData[a_context.sex] : nullptr;
			return face && face->presetNPCs && !face->presetNPCs->empty() ? (*face->presetNPCs)[0] : nullptr;
		};
		auto source = templateOf(race);
		if (const auto data = RE::TESDataHandler::GetSingleton(); !source && data) {
			for (const auto other : data->GetFormArray<RE::TESRace>()) {
				if (other && other != race && other->data.flags.any(RE::RACE_DATA::Flag::kPlayable) && (source = templateOf(other))) {
					break;
				}
			}
		}
		if (!source) {
			a_error = "No character template for this race / sex";
			return false;
		}
		if (!Create(a_error)) {
			return false;
		}
		ClearAppearance();
		base->Copy(source);
		const bool sharedFaceData = base->faceData && base->faceData == source->faceData;
		if (!EnsurePrivateFaceData(base->faceData, static_cast<const RE::TESNPC::FaceData*>(source->faceData),
				[] { return RE::malloc<RE::TESNPC::FaceData>(); })) {
			a_error = "Could not allocate independent preview face data";
			return false;
		}
		if (sharedFaceData) {
			SKSE::log::debug("Preset preview copied shared default face data from template {:08X}", source->formID);
		}
		if ((base->headParts && base->headParts == source->headParts) || (base->faceData && base->faceData == source->faceData) ||
			(base->headRelatedData && base->headRelatedData == source->headRelatedData) || (base->tintLayers && base->tintLayers == source->tintLayers)) {
			faulted = true;
			a_error = "Engine returned shared appearance data; preview refused";
			return false;
		}
		base->faceNPC = nullptr;
		base->race = race;
		base->originalRace = race;
		base->height = 1.0f;
		base->defaultOutfit = nullptr;
		base->sleepOutfit = nullptr;
		base->actorData.actorBaseFlags.reset(RE::ACTOR_BASE_DATA::Flag::kUsesTemplate);
		base->actorData.templateUseFlags.reset();
		if (a_context.sex) {
			base->actorData.actorBaseFlags.set(RE::ACTOR_BASE_DATA::Flag::kFemale);
		} else {
			base->actorData.actorBaseFlags.reset(RE::ACTOR_BASE_DATA::Flag::kFemale);
		}
		actor->SetObjectReference(base);
		if (!Isolated()) {
			a_error = "Preview actor changed ownership";
			return false;
		}
		return appearance.Load(actor.get(), a_path, a_tint, a_error);
	}

	bool PreviewActor::BuildStep(RE::NiPointer<RE::NiAVObject>& a_model, std::string& a_error)
	{
		if (!Isolated()) {
			a_error = "Preview actor is no longer isolated";
			return true;
		}
		static const NativeNPCParts parts{
			REL::Relocation<decltype(NativeNPCParts::prepareSkin)>{ REL::ID(15676) }.get(),
			REL::Relocation<decltype(NativeNPCParts::createHead)>{ REL::ID(24731) }.get(),
			REL::Relocation<decltype(NativeNPCParts::attachHead)>{ REL::ID(24732) }.get(),
			REL::Relocation<decltype(NativeNPCParts::attachSkin)>{ REL::ID(15678) }.get()
		};
		if (buildPhase == BuildPhase::kCloneModel) {
			buildNode = RE::NiPointer<RE::NiAVObject>{ ClonePreviewNpcModel(base, actor.get()) };
			if (!buildNode) {
				a_error = "Engine could not build the independent character";
				return true;
			}
			actor->Set3D(buildNode.get(), false);
			buildPhase = BuildPhase::kPrepareSkin;
			return false;
		}
		auto       biped = actor->GetActorRuntimeData().biped;
		const auto race = base->race;
		const auto skin = base->skin ? base->skin : (race ? race->skin : nullptr);
		if (!biped || !biped->root || !race || !skin) {
			a_error = "Independent skeleton or race skin unavailable";
			return true;
		}
		const PartSubject subject{ base, actor.get(), biped.get(), race, skin, static_cast<std::uint32_t>(base->GetSex()) };
		const auto        assemble = [&](PartStage a_stage) {
			switch (AssemblePart(parts, a_stage, subject, buildHead, faceResource)) {
			case AssemblyResult::kReady:
				return true;
			case AssemblyResult::kMissingHead:
				a_error = "Engine could not generate the preset head";
				return false;
			default:
				a_error = "Preview character parts were refused";
				return false;
			}
		};
		const auto phase = buildPhase;
		if (phase != BuildPhase::kDone) {
			buildPhase = static_cast<BuildPhase>(std::to_underlying(phase) + 1);
		}
		switch (phase) {
		case BuildPhase::kPrepareSkin:
			if (!assemble(PartStage::kPrepareSkin)) {
				return true;
			}
			break;
		case BuildPhase::kCreateHead:
			if (!assemble(PartStage::kCreateHead)) {
				return true;
			}
			break;
		case BuildPhase::kAttachHead:
			if (!assemble(PartStage::kAttachHead)) {
				return true;
			}
			if (!buildHead->parent) {
				a_error = "Generated preset head was not attached to its skeleton";
				return true;
			}
			break;
		case BuildPhase::kAttachSkin:
			if (!assemble(PartStage::kAttachSkin)) {
				return true;
			}
			break;
		// game only tints loaded actors
		case BuildPhase::kApplyAppearance:
			appearance.Apply(actor.get());
			actor->UpdateHairColor();
			actor->UpdateSkinColor();
			break;
		default:
			{
				RE::NiUpdateData update{};
				update.flags.set(RE::NiUpdateData::Flag::kDirty, RE::NiUpdateData::Flag::kDisableCollision);
				buildNode->Update(update);
				a_model = buildNode;
				return true;
			}
		}
		return false;
	}
}
