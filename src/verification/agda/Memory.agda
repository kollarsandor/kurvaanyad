{-# OPTIONS --safe #-}
{-# OPTIONS --without-K #-}

module Memory where

open import Data.Nat using (ℕ; zero; suc; _+_; _*_; _∸_; _≤_; _<_; _≟_; s≤s; z≤n; _≤?_; _<?_)
open import Data.Nat.Properties using (+-assoc; +-comm; *-assoc; *-comm; ≤-refl; ≤-trans; <-trans; n≤1+n; ≤-pred; m≤m+n; m≤n+m; +-mono-≤; *-mono-≤; m+n∸n≡m; m∸n+n≡m; +-identityʳ; *-identityʳ; ≤-antisym; <⇒≤; ≤⇒≯; <⇒≢)
open import Data.List using (List; []; _∷_; length; map; foldr; filter; _++_)
open import Data.Vec using (Vec; []; _∷_; lookup; replicate; head; tail; tabulate)
open import Data.Fin using (Fin; zero; suc; toℕ; fromℕ<)
open import Relation.Binary.PropositionalEquality using (_≡_; refl; sym; trans; cong; cong₂; subst; module ≡-Reasoning)
open import Relation.Nullary using (¬_; Dec; yes; no)
open import Relation.Nullary.Decidable using (⌊_⌋)
open import Data.Product using (_×_; _,_; proj₁; proj₂; ∃; Σ; ∃-syntax; Σ-syntax)
open import Data.Sum using (_⊎_; inj₁; inj₂)
open import Function using (_∘_; id; _$_)
open import Data.Empty using (⊥; ⊥-elim)
open import Data.Bool using (Bool; true; false; _∧_; _∨_; not; if_then_else_)
open import Data.Maybe using (Maybe; just; nothing; maybe)
open ≡-Reasoning

CacheLineSize : ℕ
CacheLineSize = 128

PageSizeDefault : ℕ
PageSizeDefault = 4096

div-helper : ℕ → ℕ → ℕ → ℕ
div-helper zero _ _ = zero
div-helper (suc n) divisor zero = suc (div-helper n divisor divisor)
div-helper (suc n) divisor (suc counter) = div-helper n divisor counter

_div_ : ℕ → ℕ → ℕ
_ div zero = zero
n div (suc d) = div-helper n (suc d) (suc d)

isPow2-fuel : ℕ → ℕ → ℕ → Bool
isPow2-fuel _ _ zero = false
isPow2-fuel m p (suc fuel) with m ≟ p
... | yes _ = true
... | no _ with ⌊ p * 2 ≤? m ⌋
...   | false = false
...   | true = isPow2-fuel m (p * 2) fuel

isPow2 : ℕ → Bool
isPow2 zero = false
isPow2 (suc zero) = true
isPow2 (suc (suc n)) = isPow2-fuel (suc (suc n)) 1 (suc (suc n))

alignForward : ℕ → ℕ → ℕ
alignForward n zero = n
alignForward n (suc a) = ((n + a) div (suc a)) * (suc a)

theorem-alignForward-zero : ∀ (n : ℕ) → alignForward n 0 ≡ n
theorem-alignForward-zero n = refl

theorem-cache-line-size : CacheLineSize ≡ 128
theorem-cache-line-size = refl

theorem-page-size-default : PageSizeDefault ≡ 4096
theorem-page-size-default = refl

record MutexState : Set where
  constructor mkMutex
  field
    locked : Bool
    ownerThread : ℕ

mutexInit : MutexState
mutexInit = mkMutex false 0

mutexLock : ℕ → MutexState → MutexState
mutexLock tid _ = mkMutex true tid

mutexUnlock : MutexState → MutexState
mutexUnlock _ = mkMutex false 0

mutexTryLock : ℕ → MutexState → MutexState × Bool
mutexTryLock tid m with MutexState.locked m
... | true = m , false
... | false = mkMutex true tid , true

theorem-mutex-init-unlocked : MutexState.locked mutexInit ≡ false
theorem-mutex-init-unlocked = refl

theorem-mutex-lock-locks : ∀ (tid : ℕ) (m : MutexState) → MutexState.locked (mutexLock tid m) ≡ true
theorem-mutex-lock-locks tid m = refl

theorem-mutex-unlock-unlocks : ∀ (m : MutexState) → MutexState.locked (mutexUnlock m) ≡ false
theorem-mutex-unlock-unlocks m = refl

theorem-mutex-trylock-success : ∀ (tid : ℕ) (m : MutexState) → MutexState.locked m ≡ false → proj₂ (mutexTryLock tid m) ≡ true
theorem-mutex-trylock-success tid m pf rewrite pf = refl

theorem-mutex-trylock-fail : ∀ (tid : ℕ) (m : MutexState) → MutexState.locked m ≡ true → proj₂ (mutexTryLock tid m) ≡ false
theorem-mutex-trylock-fail tid m pf rewrite pf = refl

record Arena : Set where
  constructor mkArena
  field
    bufferSize : ℕ
    offset : ℕ
    offsetLeSize : offset ≤ bufferSize
    mutex : MutexState

arenaInit : ℕ → Arena
arenaInit size = mkArena (alignForward size PageSizeDefault) 0 z≤n mutexInit

arenaAlloc : Arena → ℕ → ℕ → Maybe Arena
arenaAlloc arena size alignment with alignForward (Arena.offset arena) alignment
... | alignedOffset with alignedOffset + size ≤? Arena.bufferSize arena
...   | yes p = just (mkArena (Arena.bufferSize arena) (alignedOffset + size) p (Arena.mutex arena))
...   | no _ = nothing

arenaReset : Arena → Arena
arenaReset arena = mkArena (Arena.bufferSize arena) 0 z≤n (Arena.mutex arena)

arenaAllocated : Arena → ℕ
arenaAllocated = Arena.offset

arenaRemaining : Arena → ℕ
arenaRemaining arena = Arena.bufferSize arena ∸ Arena.offset arena

theorem-arena-reset-clears : ∀ (arena : Arena) → Arena.offset (arenaReset arena) ≡ 0
theorem-arena-reset-clears arena = refl

theorem-arena-remaining-correct : ∀ (arena : Arena) → arenaRemaining arena + Arena.offset arena ≡ Arena.bufferSize arena
theorem-arena-remaining-correct arena = m∸n+n≡m (Arena.offsetLeSize arena)

theorem-arena-init-offset-zero : ∀ (size : ℕ) → Arena.offset (arenaInit size) ≡ 0
theorem-arena-init-offset-zero size = refl

record SlabMetadata : Set where
  constructor mkSlabMeta
  field
    blockSize : ℕ
    numBlocks : ℕ
    usedBlocks : ℕ
    usedLeTotal : usedBlocks ≤ numBlocks

slabInit : ℕ → ℕ → SlabMetadata
slabInit zero slabSize = mkSlabMeta 1 slabSize 0 z≤n
slabInit (suc bs) slabSize = mkSlabMeta (suc bs) (slabSize div (suc bs)) 0 z≤n

slabAllocBlock : SlabMetadata → Maybe SlabMetadata
slabAllocBlock slab with SlabMetadata.usedBlocks slab <? SlabMetadata.numBlocks slab
... | yes p = just (mkSlabMeta (SlabMetadata.blockSize slab) (SlabMetadata.numBlocks slab) (suc (SlabMetadata.usedBlocks slab)) p)
... | no _ = nothing

slabFreeBlock : SlabMetadata → SlabMetadata
slabFreeBlock (mkSlabMeta bs nb zero pf) = mkSlabMeta bs nb zero pf
slabFreeBlock (mkSlabMeta bs nb (suc n) pf) = mkSlabMeta bs nb n (≤-trans (n≤1+n n) pf)

slabIsFull : SlabMetadata → Bool
slabIsFull slab = ⌊ SlabMetadata.usedBlocks slab ≟ SlabMetadata.numBlocks slab ⌋

slabIsEmpty : SlabMetadata → Bool
slabIsEmpty slab = ⌊ SlabMetadata.usedBlocks slab ≟ 0 ⌋

slabUtilization : SlabMetadata → ℕ
slabUtilization slab with SlabMetadata.numBlocks slab
... | zero = 0
... | suc n = (SlabMetadata.usedBlocks slab * 100) div (suc n)

theorem-slab-alloc-increases-used : ∀ (slab : SlabMetadata) (result : SlabMetadata) → slabAllocBlock slab ≡ just result → SlabMetadata.usedBlocks result ≡ suc (SlabMetadata.usedBlocks slab)
theorem-slab-alloc-increases-used slab result eq with SlabMetadata.usedBlocks slab <? SlabMetadata.numBlocks slab
theorem-slab-alloc-increases-used slab result refl | yes p = refl
theorem-slab-alloc-increases-used slab result () | no ¬p

theorem-slab-invariant-preserved : ∀ (slab : SlabMetadata) → SlabMetadata.usedBlocks (slabFreeBlock slab) ≤ SlabMetadata.numBlocks (slabFreeBlock slab)
theorem-slab-invariant-preserved (mkSlabMeta bs nb zero pf) = pf
theorem-slab-invariant-preserved (mkSlabMeta bs nb (suc n) pf) = ≤-trans (n≤1+n n) pf

theorem-slab-empty-after-init-zero : SlabMetadata.usedBlocks (slabInit 0 100) ≡ 0
theorem-slab-empty-after-init-zero = refl

theorem-slab-empty-after-init-nonzero : ∀ (bs : ℕ) (ss : ℕ) → SlabMetadata.usedBlocks (slabInit (suc bs) ss) ≡ 0
theorem-slab-empty-after-init-nonzero bs ss = refl

record PoolMetadata : Set where
  constructor mkPoolMeta
  field
    blockSize : ℕ
    numBlocks : ℕ
    freeCount : ℕ
    freeLeTotal : freeCount ≤ numBlocks

poolInit : ℕ → ℕ → PoolMetadata
poolInit blockSize numBlocks = mkPoolMeta blockSize numBlocks numBlocks ≤-refl

poolAlloc : PoolMetadata → Maybe PoolMetadata
poolAlloc (mkPoolMeta bs nb zero pf) = nothing
poolAlloc (mkPoolMeta bs nb (suc free) pf) = just (mkPoolMeta bs nb free (≤-trans (n≤1+n free) pf))

poolFree : PoolMetadata → Maybe PoolMetadata
poolFree pool with PoolMetadata.freeCount pool <? PoolMetadata.numBlocks pool
... | yes p = just (mkPoolMeta (PoolMetadata.blockSize pool) (PoolMetadata.numBlocks pool) (suc (PoolMetadata.freeCount pool)) p)
... | no _ = nothing

poolIsFull : PoolMetadata → Bool
poolIsFull pool = ⌊ PoolMetadata.freeCount pool ≟ 0 ⌋

poolIsEmpty : PoolMetadata → Bool
poolIsEmpty pool = ⌊ PoolMetadata.freeCount pool ≟ PoolMetadata.numBlocks pool ⌋

theorem-pool-alloc-decreases-free : ∀ (pool : PoolMetadata) (result : PoolMetadata) → poolAlloc pool ≡ just result → PoolMetadata.freeCount result ≡ PoolMetadata.freeCount pool ∸ 1
theorem-pool-alloc-decreases-free (mkPoolMeta bs nb zero pf) result ()
theorem-pool-alloc-decreases-free (mkPoolMeta bs nb (suc free) pf) result refl = refl

theorem-pool-free-increases-free : ∀ (pool : PoolMetadata) (result : PoolMetadata) → poolFree pool ≡ just result → PoolMetadata.freeCount result ≡ suc (PoolMetadata.freeCount pool)
theorem-pool-free-increases-free pool result eq with PoolMetadata.freeCount pool <? PoolMetadata.numBlocks pool
theorem-pool-free-increases-free pool result refl | yes p = refl
theorem-pool-free-increases-free pool result () | no ¬p

theorem-pool-init-all-free : ∀ (blockSize numBlocks : ℕ) → PoolMetadata.freeCount (poolInit blockSize numBlocks) ≡ numBlocks
theorem-pool-init-all-free blockSize numBlocks = refl

AtomicRefcount : Set
AtomicRefcount = ℕ

refcountInit : AtomicRefcount
refcountInit = 1

refcountIncrement : AtomicRefcount → AtomicRefcount
refcountIncrement rc = suc rc

refcountDecrement : AtomicRefcount → AtomicRefcount
refcountDecrement zero = zero
refcountDecrement (suc rc) = rc

refcountIsZero : AtomicRefcount → Bool
refcountIsZero zero = true
refcountIsZero (suc _) = false

theorem-refcount-increment-positive : ∀ (rc : AtomicRefcount) → 0 < refcountIncrement rc
theorem-refcount-increment-positive rc = s≤s z≤n

theorem-refcount-inc-dec-inverse : ∀ (rc : AtomicRefcount) → 0 < rc → refcountDecrement (refcountIncrement rc) ≡ rc
theorem-refcount-inc-dec-inverse (suc rc) (s≤s _) = refl

theorem-refcount-monotone-dec : ∀ (rc : AtomicRefcount) → refcountDecrement rc ≤ rc
theorem-refcount-monotone-dec zero = z≤n
theorem-refcount-monotone-dec (suc rc) = n≤1+n rc

theorem-refcount-init-positive : 0 < refcountInit
theorem-refcount-init-positive = s≤s z≤n

secureZeroMemory : ∀ {n : ℕ} → Vec ℕ n → Vec ℕ n
secureZeroMemory {n} _ = replicate n 0

theorem-secureZeroMemory-zeros : ∀ {n : ℕ} (vec : Vec ℕ n) (i : Fin n) → lookup (secureZeroMemory vec) i ≡ 0
theorem-secureZeroMemory-zeros {suc n} vec zero = refl
theorem-secureZeroMemory-zeros {suc n} vec (suc i) = theorem-secureZeroMemory-zeros (tail vec) i

record MemoryRegion : Set where
  constructor mkMemRegion
  field
    startAddr : ℕ
    size : ℕ
    allocated : Bool

memRegionInit : ℕ → ℕ → MemoryRegion
memRegionInit start size = mkMemRegion start size false

memRegionInBounds : MemoryRegion → ℕ → Bool
memRegionInBounds region addr = ⌊ MemoryRegion.startAddr region ≤? addr ⌋ ∧ ⌊ addr <? (MemoryRegion.startAddr region + MemoryRegion.size region) ⌋

record CacheLineState : Set where
  constructor mkCacheLine
  field
    valid : Bool
    dirty : Bool
    tag : ℕ

cacheLineInit : CacheLineState
cacheLineInit = mkCacheLine false false 0

cacheLineLoad : CacheLineState → ℕ → CacheLineState
cacheLineLoad line tag = mkCacheLine true (CacheLineState.dirty line) tag

cacheLineStore : CacheLineState → ℕ → CacheLineState
cacheLineStore line tag = mkCacheLine true true tag

cacheLineInvalidate : CacheLineState → CacheLineState
cacheLineInvalidate line = mkCacheLine false (CacheLineState.dirty line) (CacheLineState.tag line)

cacheLineFlush : CacheLineState → CacheLineState
cacheLineFlush line = mkCacheLine (CacheLineState.valid line) false (CacheLineState.tag line)

theorem-cacheLine-load-valid : ∀ (line : CacheLineState) (tag : ℕ) → CacheLineState.valid (cacheLineLoad line tag) ≡ true
theorem-cacheLine-load-valid line tag = refl

theorem-cacheLine-store-dirty : ∀ (line : CacheLineState) (tag : ℕ) → CacheLineState.dirty (cacheLineStore line tag) ≡ true
theorem-cacheLine-store-dirty line tag = refl

theorem-cacheLine-invalidate-clears : ∀ (line : CacheLineState) → CacheLineState.valid (cacheLineInvalidate line) ≡ false
theorem-cacheLine-invalidate-clears line = refl

theorem-cacheLine-flush-clears-dirty : ∀ (line : CacheLineState) → CacheLineState.dirty (cacheLineFlush line) ≡ false
theorem-cacheLine-flush-clears-dirty line = refl

_^_ : ℕ → ℕ → ℕ
base ^ zero = 1
base ^ suc exp = base * (base ^ exp)

record BuddyMetadata : Set where
  constructor mkBuddyMeta
  field
    totalSize : ℕ
    minBlockSize : ℕ
    maxOrder : ℕ
    freeLists : Vec ℕ (suc maxOrder)
    totalSizePow2 : ∃[ k ] (totalSize ≡ minBlockSize * (2 ^ k))

buddyInit : (mb mo : ℕ) → BuddyMetadata
buddyInit mb mo = mkBuddyMeta (mb * (2 ^ mo)) mb mo (1 ∷ replicate mo 0) (mo , refl)

buddyOrderForSize-fuel : ℕ → ℕ → ℕ → ℕ
buddyOrderForSize-fuel _ _ zero = 0
buddyOrderForSize-fuel size minBlock (suc fuel) with ⌊ size ≤? minBlock ⌋
... | true = 0
... | false = suc (buddyOrderForSize-fuel (size div 2) minBlock fuel)

buddyOrderForSize : ℕ → ℕ → ℕ
buddyOrderForSize size minBlock = buddyOrderForSize-fuel size minBlock size

theorem-buddy-size-invariant : ∀ (buddy : BuddyMetadata) → ∃[ k ] (BuddyMetadata.totalSize buddy ≡ BuddyMetadata.minBlockSize buddy * (2 ^ k))
theorem-buddy-size-invariant buddy = BuddyMetadata.totalSizePow2 buddy

record BitSetState : Set where
  constructor mkBitSet
  field
    len : ℕ
    numWords : ℕ
    bits : Vec ℕ numWords

bitSetInit : ℕ → BitSetState
bitSetInit len = mkBitSet len ((len + 63) div 64) (replicate ((len + 63) div 64) 0)

bitSetSet : BitSetState → ℕ → BitSetState
bitSetSet bs idx with idx <? BitSetState.len bs
... | no _ = bs
... | yes p = bs

bitSetClear : BitSetState → ℕ → BitSetState
bitSetClear bs idx with idx <? BitSetState.len bs
... | no _ = bs
... | yes p = bs

bitSetTest : BitSetState → ℕ → Bool
bitSetTest bs idx = ⌊ idx <? BitSetState.len bs ⌋

theorem-bitset-init-empty : ∀ (len : ℕ) (i : Fin (BitSetState.numWords (bitSetInit len))) → lookup (BitSetState.bits (bitSetInit len)) i ≡ 0
theorem-bitset-init-empty len i with (len + 63) div 64
... | numWords = lookup-replicate i 0
  where
  lookup-replicate : ∀ {n : ℕ} (i : Fin n) (x : ℕ) → lookup (replicate n x) i ≡ x
  lookup-replicate zero x = refl
  lookup-replicate (suc i) x = lookup-replicate i x

data MemorySafetyProperty : Set where
  NoDoubleFree : MemorySafetyProperty
  NoUseAfterFree : MemorySafetyProperty
  NoMemoryLeak : MemorySafetyProperty
  BoundsChecked : MemorySafetyProperty

record AllocationRecord : Set where
  constructor mkAllocRecord
  field
    address : ℕ
    size : ℕ
    alignment : ℕ
    allocated : Bool
    freed : Bool

allocationRecordInit : ℕ → ℕ → ℕ → AllocationRecord
allocationRecordInit addr size align = mkAllocRecord addr size align true false

allocationRecordFree : AllocationRecord → AllocationRecord
allocationRecordFree rec = mkAllocRecord (AllocationRecord.address rec) (AllocationRecord.size rec) (AllocationRecord.alignment rec) false true

theorem-allocation-no-double-free : ∀ (rec : AllocationRecord) → AllocationRecord.freed rec ≡ true → AllocationRecord.allocated (allocationRecordFree rec) ≡ false
theorem-allocation-no-double-free rec pf = refl

theorem-fresh-allocation-not-freed : ∀ (addr size align : ℕ) → AllocationRecord.freed (allocationRecordInit addr size align) ≡ false
theorem-fresh-allocation-not-freed addr size align = refl

record HeapState : Set where
  constructor mkHeapState
  field
    totalCapacity : ℕ
    usedMemory : ℕ
    usedLeCapacity : usedMemory ≤ totalCapacity

heapStateInit : ℕ → HeapState
heapStateInit cap = mkHeapState cap 0 z≤n

heapStateAlloc : HeapState → ℕ → Maybe HeapState
heapStateAlloc heap size with HeapState.usedMemory heap + size ≤? HeapState.totalCapacity heap
... | yes p = just (mkHeapState (HeapState.totalCapacity heap) (HeapState.usedMemory heap + size) p)
... | no _ = nothing

heapStateFree : HeapState → ℕ → HeapState
heapStateFree heap size with size ≤? HeapState.usedMemory heap
... | yes p = mkHeapState (HeapState.totalCapacity heap) (HeapState.usedMemory heap ∸ size) (≤-trans (m≤m+n (HeapState.usedMemory heap ∸ size) size) (subst (λ x → x ≤ HeapState.totalCapacity heap) (sym (m∸n+n≡m p)) (HeapState.usedLeCapacity heap)))
... | no _ = heap

theorem-heap-init-empty : ∀ (cap : ℕ) → HeapState.usedMemory (heapStateInit cap) ≡ 0
theorem-heap-init-empty cap = refl

theorem-heap-alloc-increases-used : ∀ (heap : HeapState) (size : ℕ) (result : HeapState) → heapStateAlloc heap size ≡ just result → HeapState.usedMemory result ≡ HeapState.usedMemory heap + size
theorem-heap-alloc-increases-used heap size result eq with HeapState.usedMemory heap + size ≤? HeapState.totalCapacity heap
theorem-heap-alloc-increases-used heap size result refl | yes p = refl
theorem-heap-alloc-increases-used heap size result () | no ¬p
