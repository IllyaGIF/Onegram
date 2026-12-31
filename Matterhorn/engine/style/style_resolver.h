#pragma once

#include "css/sheet_store.h"
#include "css/selector_matcher.h"
#include "dom/document.h"
#include "dom/node_release.h"
#include "style/animation.h"
#include "style/computed_style.h"
#include "style/match_reuse.h"
#include "style/rule_set.h"
#include "style/value_converter.h"

namespace mh::style {

class AncestorFilter {
public:
    AncestorFilter();

    void push(const dom::ElementData& data, const AtomTable& atoms);
    void pop(const dom::ElementData& data, const AtomTable& atoms);
    bool mayContain(const u32 hashes[4]) const;
    void clear();

private:
    void add(u32 hash, int delta);

    static constexpr u32 kBits = 12;
    static constexpr u32 kSize = 1u << kBits;
    u8 m_counters[kSize];
};

class StyleResolver {
public:
    explicit StyleResolver(css::SheetStore& store);
    ~StyleResolver();

    StyleResolver(const StyleResolver&) = delete;
    StyleResolver& operator=(const StyleResolver&) = delete;

    void setEnvironment(const css::MediaEnvironment& environment);
    void setQuirks(bool quirks);
    bool setFontUnitSource(FontUnitSource* source);
    void setAuthorSheets(const SheetEntry* sheets, u32 count);
    void rebuild();

    const ComputedStyle& initialStyle() const { return *m_initial; }
    StyleRef resolveCanvasFont(StringView font, const ComputedStyle* element);
    StyleRef serializedCanvasFont(StringView font);
    bool resolveAttributeLength(StringView text, const ComputedStyle& style, float& pixels);
    StyleRef resolveElement(dom::Element*, const ComputedStyle* parent, bool animate = true);
    const ComputedStyle* resolveStyleForCSSOM(dom::Document&, dom::Element*);
    const dom::Element* nearestRendered(const dom::Document&, dom::Element*) const;
    StyleRef resolvePseudoElement(dom::Element* element, css::PseudoElement pseudo, const ComputedStyle& elementStyle, bool generatedBox = false);
    StyleRef generatedPseudoElement(dom::Element* element, css::PseudoElement pseudo, const ComputedStyle& elementStyle);
    bool hasGeneratedBoxes(dom::Element* element) const;
    void resolveDocument(dom::Document& document);
    struct Pass {
        u32 resolved;
        u32 changed;
        bool all;
        const char* cause;
        const dom::Element* widest;
        u32 widestCount;
        u32 matchedAddedRules;
    };
    const Pass& lastPass() const { return m_lastPass; }
    enum class Registration : u8 { Accepted, InvalidSyntax, Duplicate };
    Registration registerProperty(StringView name, StringView syntax, bool inherits, const StringView* initial);
    const css::PropertyRule* registeredProperty(Atom name) const;
    void invalidateAll(const char* cause)
    {
        m_recalcAll = true;
        m_recalcCause = cause;
        ++m_matchingVersion;
    }
    void invalidateElement(dom::Element* element);
    void invalidateClasses(dom::Element* element, const Atom* previous, u32 previousCount);
    void invalidateAttribute(dom::Element* element, StringView name);
    void invalidateInlineStyle(dom::Element* element);
    void invalidateFormControl(dom::Element* element);
    bool tracksCustomState() const { return m_rules.hasCustomStateSelectors() || m_rules.hasScopedRules(); }
    void invalidateCustomState(dom::Element* element);
    void invalidateFocus(dom::Element* element);
    void invalidateInsertion(dom::Node* node);
    void invalidateInsertions(dom::Node* first, dom::Node* last);
    void invalidateFilledElement(dom::Element* element);
    void invalidateRemoval(dom::Node* node);
    void invalidateChildren(dom::Node* parent);
    void beginAnimationUpdate(double time);
    void updateAnimationTime(double time);
    bool usesNodes(const dom::DetachedTree& tree) const;
    void forgetNodes(const dom::DetachedTree& tree);
    void finishAnimationUpdate();
    double animationFrameTime() const { return m_animationTime; }
    bool visualMotion(dom::Element* element, css::PseudoElement pseudo, VisualMotion& motion) const;
    void visualStops(dom::Element* element, css::PseudoElement pseudo, VisualPart part, Vector<float, Pool::Style>& stops) const;
    StyleRef visualStyleAt(dom::Element* element, css::PseudoElement pseudo, double time, VisualPart part);
    using IndependentAnimation = bool (*)(const void* context, const dom::Element* element);
    void setIndependentAnimation(IndependentAnimation test, const void* context)
    {
        m_independentAnimation = test;
        m_independentAnimationContext = context;
    }
    bool needsAnimationFrame() const { return m_animationsRunning || m_pendingCssEvents; }
    double nextAnimationTime(double now) const;
    bool hasRestingAnimations() const { return m_restingUntil < __builtin_huge_val(); }
    double animationSampleTime(const dom::Element* element) const;
    bool wakeAnimations(dom::Element* element, double now);
    static bool isVisualProperty(css::PropertyId property);
    void setAnimationsEnabled(bool enabled) { m_animationsEnabled = enabled; }
    void setAnimationEventSampling(bool enabled) { m_animationEventSampling = enabled; }
    bool hasAnimationTargets() const { return !m_animationPlayers.isEmpty() || !m_transitionTargets.isEmpty(); }
    bool hasAnimationEvents() const { return !m_animationEvents.isEmpty(); }
    Vector<AnimationEvent, Pool::Style> takeAnimationEvents();
    void completeAnimationEvent(u32);
    void removedAnimationSubtree(dom::Node*, double now = __builtin_nan(""));
    void animationsFor(dom::Node*, bool subtree, Vector<u32, Pool::Script>&) const;
    bool animationInfo(u32, double now, AnimationInfo&) const;
    bool animationAction(u32, double now, AnimationAction, double, dom::Element*);
    u32 createAnimation(double now);
    bool configureAnimation(u32, dom::Element*, const AnimationTiming&, StringView easing, Keyword composition,
        css::PseudoElement, const AnimationFrameInput*, u32 count, bool updateKeyframes, bool iterationAccumulate);
    void animationKeyframes(u32, Vector<AnimationFrameInput, Pool::Script>&, Arena&) const;
    bool commitAnimation(u32, Vector<AnimationStyleValue, Pool::Script>&, Arena&, StyleRef&);
    using SizeContainers = HashMap<dom::Element*, css::ContainerDimensions, DefaultHash<dom::Element*>, Pool::Style>;
    bool replaceSizeContainers(SizeContainers&& containers);
    bool hasSizeContainers() const { return m_hasSizeContainers; }
    using RestyledElements = HashMap<const dom::ElementData*, StyleRef, DefaultHash<const dom::ElementData*>, Pool::Style>;
    const RestyledElements& restyledElements() const { return m_restyled; }
    u32 matchingVersion() const { return m_matchingVersion; }
    struct GeneratedRestyle {
        const dom::ElementData* owner;
        css::PseudoElement pseudo;
        StyleRef previous;
        StyleRef next;
    };
    using GeneratedRestyles = Vector<GeneratedRestyle, Pool::Style>;
    const GeneratedRestyles& generatedRestyles() const { return m_generatedRestyles; }
    bool hasRestyles() const { return !m_restyled.isEmpty() || !m_generatedRestyles.isEmpty(); }
    bool tracksRestyles() const { return m_tracksRestyles; }
    void clearRestyles();
    void retainGeneratedTransitions();
    bool animatesMarkerOrBackdrop() const;
    StyleCache& cache() { return m_cache; }
    const RuleSet& rules() const { return m_rules; }
    const css::MediaEnvironment& environment() const { return m_environment; }
    bool usesDynamicHeight() const { return m_usesDynamicHeight; }
    static void releaseElementData(dom::ElementData& data, void* context);

private:
    struct CascadeSlot {
        const css::Declaration* declaration;
        u32 generation;
        u32 match;
        u16 layer;
        CascadeOrigin origin;
        u8 important;
    };

    struct CustomSlot {
        Atom name;
        const css::Declaration* declaration;
        u32 match;
        u16 layer;
        CascadeOrigin origin;
    };

    struct CustomState {
        Atom name;
        StringView text;
        u8 state;
        bool inherits;
        bool registered;
    };

    struct ResolveState;
    bool acceptRegisteredValue(ResolveState& state, CustomState& custom);
    struct PixelLengthWinner {
        u32 match;
        u32 item;
        css::PropertyId property;
    };
    using PixelLengthWinners = Vector<PixelLengthWinner, Pool::Style>;

    struct MatchedStyle {
        StyleRef parent;
        Vector<MatchedBlock, Pool::Style> matches;
        StyleRef style;
        StyleRef transitionBase;
        Vector<css::PropertyId, Pool::Style> important;
        css::PseudoElement pseudo { css::PseudoElement::None };
        PixelLengthWinners pixelWinners;

        bool accepts(const ResolveState&, bool link) const;
        bool acceptsOtherPixels(const ResolveState&, bool link) const;
    };
    using MatchedStyles = HashMap<u32, MatchedStyle, DefaultHash<u32>, Pool::Style>;

    struct AnimatedBase {
        StyleRef style;
        Vector<css::PropertyId, Pool::Style> important;
        u32 generation { 0 };
        double sampled { 0 };
        bool resting { false };
        bool woken { false };
    };

    struct CustomResolution {
        Ref<CustomPropertyMap> parent;
        Vector<const css::DeclarationBlock*, Pool::Style> blocks;
        Ref<CustomPropertyMap> inherited;
        Ref<CustomPropertyMap> plain;

        bool accepts(const CustomPropertyMap*, const Vector<const css::DeclarationBlock*, Pool::Style>&) const;
    };

    struct ParsedDeclarations;

    struct SubstitutionKey {
        const css::Declaration* declaration;
        const CustomPropertyMap* inherited;
        const CustomPropertyMap* plain;

        bool operator==(const SubstitutionKey&) const = default;
    };

    struct SubstitutionKeyHash {
        static u32 hash(const SubstitutionKey& key)
        {
            return combineHash(combineHash(DefaultHash<const css::Declaration*>::hash(key.declaration),
                DefaultHash<const CustomPropertyMap*>::hash(key.inherited)), DefaultHash<const CustomPropertyMap*>::hash(key.plain));
        }
        static bool equal(const SubstitutionKey& a, const SubstitutionKey& b) { return a == b; }
    };

    struct SubstitutedValue {
        Ref<CustomPropertyMap> inherited;
        Ref<CustomPropertyMap> plain;
        TreeRef value;
    };

    StyleRef resolveElement(dom::Element*, const ComputedStyle*, bool animate, bool share, bool captureAnimatedBase, Kin kin = kUnknownKin);
    StyleRef resolveAnimatedElement(dom::Element*, const ComputedStyle* parent, const AnimatedBase&);
    StyleRef resolveAnimationTick(dom::Element*, const ComputedStyle* parent);
    void restoreAnimatedBase(ResolveState&, dom::Element*, const ComputedStyle* parent, const AnimatedBase&);
    void storeAnimatedBase(ResolveState&, dom::Element*);
    void collectImportantProperties(const ResolveState&, Vector<css::PropertyId, Pool::Style>&) const;
    bool animatesCustomProperties(dom::Element*) const;
    void applyAnimatedEffects(ResolveState&, dom::Element*, css::PseudoElement, const ComputedStyle* parent);
    void sweepStyleCache();
    void invalidateChangedRules();
    bool canShareStyle(dom::Element*, const ResolveState&) const;
    bool canSharePseudoStyle(dom::Element*, css::PseudoElement, const ResolveState&) const;
    u32 matchedStyleKey(const ComputedStyle& parent, css::PseudoElement, const Vector<MatchedBlock, Pool::Style>&, bool link) const;
    u32 pixelVariantKey(const ComputedStyle& parent, const Vector<MatchedBlock, Pool::Style>&, bool link) const;
    bool findPixelWinners(const ResolveState&, PixelLengthWinners&) const;
    StyleRef resolvePixelVariant(const MatchedStyle&, ResolveState&, dom::Element*, const ComputedStyle& parent);
    void rememberPixelVariant(u32 key, const ComputedStyle& parent, dom::Element*, const ResolveState&, const StyleRef&, PixelLengthWinners&&);
    void rememberMatchedStyle(u32 key, const ComputedStyle& parent, dom::Element*, css::PseudoElement, ResolveState&, const StyleRef&);
    bool settleTransitions(const MatchedStyle&, dom::Element*, css::PseudoElement);
    StyleRef styleBeforeTransitions(const ComputedStyle& base, const ComputedStyle& sampled);
    StyleRef resolveTransitions(const MatchedStyle&, dom::Element*, const ComputedStyle& parent, bool captureAnimatedBase);

    void buildInitialStyle();
    void collectMatches(dom::Element* element, css::PseudoElement pseudo, Vector<MatchedBlock, Pool::Style>& matches, Kin kin = kUnknownKin);
    struct RuleScope {
        dom::Element* host { nullptr };
        u32 firstPosition { 0 };
        bool reachesElement { true };
        u8 depth { 0 };
    };
    static RuleScope ruleScope(dom::Element* element, dom::Node* elementScope, dom::Node* rulesScope, const css::MatchContext& context);
    void collectFromIndex(const RuleIndex& index, dom::Element* element, Vector<MatchedBlock, Pool::Style>& matches, css::MatchContext& context, const RuleScope& scope);
    bool matchesCue(const css::Selector& selector, dom::Element* element, dom::Element* root) const;
    bool matchesInner(const css::Selector& selector, const css::MatchContext& context) const;
    void collectSlottedRules(dom::Element* element, Vector<MatchedBlock, Pool::Style>& matches, css::MatchContext& context);
    void collectPartRules(dom::Element* element, dom::Node* treeScope, Vector<MatchedBlock, Pool::Style>& matches, css::MatchContext& context);
    void collectCueRules(dom::Element* element, dom::Node* tree, Vector<MatchedBlock, Pool::Style>& matches);
    void collectFrom(const Vector<RuleData, Pool::Style>* rules, dom::Element* element, Vector<MatchedBlock, Pool::Style>& matches, css::MatchContext& context, const RuleScope& scope);
    void findContainerUnits(ResolveState& state, dom::Element* ancestor);
    bool matchesContainer(const css::RuleCondition& rule, dom::Element* element, bool pseudo);
    bool runtimeConditionsMatch(const RuleData& data, dom::Element* element, css::MatchContext& context);
    const css::DeclarationBlock* parsedDeclarations(StringView text, bool quirks);
    void sweepParsedDeclarations();
    void releaseParsedDeclarations();
    const css::DeclarationBlock* inlineStyle(dom::Element* element);
    void collectPresentationalHints(dom::Element* element, Vector<MatchedBlock, Pool::Style>& matches);
    void cascade(ResolveState& state, const Vector<MatchedBlock, Pool::Style>& matches);
    void applyDeclaration(ResolveState& state, const css::Declaration& declaration, u32 match, const MatchedBlock& block);
    void resolveCustomProperties(ResolveState& state, const ComputedStyle* parent);
    void collectReusedCustomProperties(ResolveState& state);
    bool resolveCustom(ResolveState& state, u32 index, u32 depth);
    bool substitute(ResolveState& state, StringView text, Vector<char, Pool::Style>& output, u32 depth);
    bool lookupVariable(ResolveState& state, Atom name, StringView& value, u32 depth);
    void computeProperties(ResolveState& state, const ComputedStyle* parent);
    void computeProperty(ResolveState& state, css::PropertyId property, const ComputedStyle* parent);
    bool cascadedValue(ResolveState& state, const CascadeSlot& slot, Value& value);
    bool parsePendingValue(ResolveState& state, const css::Declaration& declaration, Value& value);
    bool declaredByRule(const ResolveState& state, u32 match) const;
    bool revertedValue(ResolveState& state, css::PropertyId property, const CascadeSlot& slot, bool layerOnly, Value& value);
    void applyValue(ResolveState& state, css::PropertyId property, const Value& value, const ComputedStyle* parent);
    void copyFromStyle(ResolveState& state, css::PropertyId property, const ComputedStyle& source);
    void adjust(ResolveState& state, dom::Element* element, const ComputedStyle* parent);
    void invalidateSiblings(dom::Node* node, bool following, bool preceding);
    void invalidatePositionedSiblings(dom::Node* node);
    void invalidateElement(dom::Element* element, const AffectedAnchors& affected);
    bool invalidateSelf(dom::Element* element, const AffectedAnchors& affected);
    void invalidateDependents(dom::Element* element, const SelectorDependents* dependents, const AffectedAnchors& affected);
    void markLanguageDependents(dom::Element* element);
    void markDependents(dom::Element* element, const SelectorDependents& dependents);
    bool markMatchingDescendants(dom::Element* element, const ActiveDependents& dependents, u8 reach);
    void markAffected(dom::Element* element, const ActiveDependents& dependents, u8 elementReach, u8 descendantReach);
    void markSiblingDependents(dom::Element* element, const ActiveDependents& dependents);
    bool distinguishesSubjects(dom::Element* element) const;
    void invalidateParent(dom::Node* parent);
    void invalidateEmptiness(dom::Node* parent, const dom::Node* changed);
    void invalidateFormAncestors(dom::Node* node);
    bool invalidateRelational(dom::Node* node, const AffectedAnchors& affected);
    void markAnimatedElements();
    void markAnimatedElement(dom::Element* element);
    double restingTime(dom::Element* element, const AnimatedBase& base) const;
    void retainAnimationState(dom::Element* element);
    void hideTransitions(dom::Element* element);
    void retainSkippedTransitions(const dom::Document& document);
    bool isRendered(const dom::Document& document, dom::Element* element) const;
    void noteRestyle(const dom::ElementData& data, StyleRef previous, const ComputedStyle* next);

    struct AnimationTarget {
        dom::Element* element;
        css::PseudoElement pseudo;

        bool operator==(const AnimationTarget&) const = default;
    };

    struct AnimationTargetHash {
        static u32 hash(const AnimationTarget& target)
        {
            return combineHash(DefaultHash<dom::Element*>::hash(target.element), static_cast<u32>(target.pseudo));
        }
        static bool equal(const AnimationTarget& a, const AnimationTarget& b) { return a == b; }
    };

    void removeAnimationTargets(dom::Element* element, double& now);

    struct AnimationPlayer {
        Atom name;
        u32 id;
        bool matched;
    };

    struct AnimationPlayers {
        Vector<AnimationPlayer, Pool::Style> list;
        u32 generation { 0 };
    };

    struct Transition {
        css::PropertyId property;
        u32 animation;
        StyleRef first;
        StyleRef last;
        StyleRef reversingStart;
        double shortening;
    };

    struct TransitionTarget {
        StyleRef base;
        Vector<Transition, Pool::Style> transitions;
        u32 generation { 0 };
    };

    void applyTransitions(ResolveState&, dom::Element*, css::PseudoElement);
    void sampleTransition(Transition&, ResolveState&);
    void interpolateTransition(const Transition&, const AnimationPlayback&, const AnimationSample&, ResolveState&);
    void detachPlayback(AnimationPlayback&, double now);
    HashMap<AnimationTarget, TransitionTarget, AnimationTargetHash, Pool::Style> m_transitionTargets;

    void applyAnimations(ResolveState&, dom::Element*, css::PseudoElement, const ComputedStyle* parent);
    void applyScriptAnimations(ResolveState&, dom::Element*, css::PseudoElement, const ComputedStyle* parent);
    void applyEffectStack(ResolveState&, const ComputedStyle*);
    void sampleCustomKeyframes(ResolveState&, const css::KeyframesRule&, const Value*, double, bool);
    void queueKeyframeSample(ResolveState&, const AnimationPlayback&, const css::KeyframesRule&, const Value*, Keyword);
    AnimationSample samplePlayback(const AnimationPlayback&) const;
    bool includesPlayback(const AnimationPlayback&) const;
    void sampleKeyframes(ResolveState&, const css::KeyframesRule&, const ComputedStyle&, const ComputedStyle* parent,
        const Value* easing, double progress, bool before, Keyword composition, double accumulationCount = 0);
    void detachAnimation(const AnimationPlayer&);
    void releasePlayback(u32);
    void removeScriptEffectTarget(u32, dom::Element*);
    void queueAnimationEvents(AnimationPlayback&, const AnimationSample&);
    void animationEvent(AnimationPlayback&, AnimationEventType, double milliseconds);

    HashMap<u32, AnimationPlayback, DefaultHash<u32>, Pool::Style> m_playback;
    u32 m_nextAnimationId { 0 };
    u32 m_commitAnimation { 0 };
    bool m_animationsEnabled { true };
    bool m_animationEventSampling { true };
    bool m_pendingCssEvents { false };
    HashMap<dom::Element*, Vector<u32, Pool::Style>, DefaultHash<dom::Element*>, Pool::Style> m_scriptAnimationTargets;

    HashMap<AnimationTarget, AnimationPlayers, AnimationTargetHash, Pool::Style> m_animationPlayers;
    HashMap<AnimationTarget, StyleRef, AnimationTargetHash, Pool::Style> m_generatedStyles;
    HashMap<dom::Element*, AnimatedBase, DefaultHash<dom::Element*>, Pool::Style> m_animatedBases;
    void forgetGeneratedStyles(dom::Element* element);
    void noteAnimatedGeneratedLayout(dom::Document& document) const;
    void noteGeneratedRestyle(const dom::ElementData& data, css::PseudoElement pseudo, const StyleRef& previous, const StyleRef& next);
    bool refreshGeneratedStyles(dom::Document& document, dom::Element* element, const ComputedStyle* previous, const ComputedStyle& next, bool animationTick);
    void refreshAnimatedGeneratedStyles(dom::Document& document);
    bool animatesGeneratedStyle(const AnimationTarget& target) const;
    bool sampledGeneratedStyle(const AnimationTarget& target) const;
    void retainGeneratedAnimation(const AnimationTarget& target);
    void stopTrackingRestyles();
    void invalidateRelationalAnchor(dom::Node* anchor, const AffectedAnchors& affected, bool preceding);
    AffectedAnchors anchorsAffectedByTree(dom::Node* root) const;
    u8 addedRulesChange(const dom::ElementData& data, const ComputedStyle* style, bool root) const;
    void invalidatePlayback(const AnimationPlayback& playback);
    Vector<AnimationEvent, Pool::Style> m_animationEvents;
    double m_animationTime { 0 };
    u32 m_animationGeneration { 0 };
    u32 m_documentGeneration { 0 };
    u32 m_renderedGeneration { 0 };
    bool m_animationsRunning { false };
    bool m_mayHideTransitions { true };
    double m_restingUntil { __builtin_huge_val() };
    IndependentAnimation m_independentAnimation { nullptr };
    const void* m_independentAnimationContext { nullptr };

    css::SheetStore& m_sheetStore;
    AtomTable& m_atoms;
    StyleCache m_cache;
    usize m_cacheSweepThreshold;
    MatchedStyles m_matchedStyles;
    float m_matchedRootFontSize { 0 };
    HashMap<u32, ParsedDeclarations*, DefaultHash<u32>, Pool::Style> m_parsedDeclarations;
    u32 m_parsedDeclarationCount { 0 };
    u32 m_parsedDeclarationLimit;
    u32 m_parsedDeclarationSweep { 0 };
    HashMap<u32, CustomResolution, DefaultHash<u32>, Pool::Style> m_customResolutions;
    HashMap<SubstitutionKey, SubstitutedValue, SubstitutionKeyHash, Pool::Style> m_substitutedValues;
    css::MediaEnvironment m_environment;
    bool m_usesDynamicHeight { false };
    const css::StyleSheet* m_userAgent { nullptr };
    const css::StyleSheet* m_quirksSheet { nullptr };
    Vector<SheetEntry, Pool::Style> m_authorSheets;
    mutable HashMap<dom::Node*, bool, DefaultHash<dom::Node*>, Pool::Style> m_authorScopes;
    mutable bool m_authorScopesCurrent { true };
    RuleSet m_rules;
    StyleRef m_initial;
    StyleRef m_canvasFont;
    Vector<char, Pool::Style> m_canvasFontText;
    AncestorFilter m_filter;
    css::RelationalMatches m_relationalMatches;
    css::SiblingMatches m_siblingMatches;
    MatchReuse m_matchReuse;
    Arena m_scratch;
    Arena m_registrationArena;
    HashMap<Atom, const css::PropertyRule*, DefaultHash<Atom>, Pool::Style> m_registrations;
    Vector<char, Pool::Style> m_hintText;
    Vector<char, Pool::Style> m_geometryHintText;
    CascadeSlot* m_slots { nullptr };
    u32 m_generation { 0 };
    bool m_quirks { false };
    FontUnitSource* m_fontUnitSource { nullptr };
    u32 m_fontUnitGeneration { 0 };
    bool m_usesFontUnits { false };
    u32 m_dependentVisits { 0 };
    bool m_dirty { true };
    bool m_matchesCues { false };
    bool m_recalcAll { true };
    const char* m_recalcCause { "initial" };
    static constexpr u32 kRebuildRules = 0xffffffffu;
    u32 m_appendedSheets { kRebuildRules };
    AddedRules m_addedRules;
    bool m_replacesSheets { false };
    SizeContainers m_sizeContainers;
    bool m_hasSizeContainers { false };
    bool m_filterActive { false };
    const ComputedStyle* m_rootStyle { nullptr };
    const ComputedStyle* m_previousStyle { nullptr };
    RestyledElements m_restyled;
    u32 m_matchingVersion { 1 };
    GeneratedRestyles m_generatedRestyles;
    bool m_tracksRestyles { false };
    bool m_generatedStylesReset { false };
    Pass m_lastPass {};
};

}
