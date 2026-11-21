#!/usr/bin/env python3
# gow2-iopn36: the front lane's control step by stretches (sound_engine.h / .cpp in ext/PS2Recomp-iop)
import os
D = r'C:\Users\lovas\Claude\God Of War II\ext\PS2Recomp-iop\ps2xIOP\src\emulator\core'

p = os.path.join(D, 'sound_engine.h')
b = open(p, 'rb').read().decode()
old = "        static void controlVoice(Lane &lane, Core &core, uint32_t index, uint64_t samples);\n"
assert b.count(old) == 1
b = b.replace(old, old + """        // gow2-iopn36: the same as controlVoice, run by stretches: the samples up to the next block decode at once (pitch
        // arithmetic), the envelope by its ticks (envelopeRun); GOW_SND_CTRL_BULK=0: controlVoice, GOW_SND_CTRL_CHECK=1:
        // both from the same state, compared ([snd-ctrl] check)
        static void controlVoiceBulk(Lane &lane, Core &core, uint32_t index, uint64_t samples);
        static uint64_t envelopeRun(Voice &v, uint64_t samples); // `samples` stepEnvelope calls; returns those run
""")
open(p, 'wb').write(b.encode())

p = os.path.join(D, 'sound_engine.cpp')
b = open(p, 'rb').read().decode()
old = """        for (Core &c : lane.cores)
            for (uint32_t index = 0; index < VoicesPerCore; ++index)
                if (c.voices[index].active)
                    controlVoice(lane, c, index, samples);
        lane.lastCycle += samples * CyclesPerSample;
    }
"""
assert b.count(old) == 1
new = """        static const bool bulk = [] { const char *e = std::getenv("GOW_SND_CTRL_BULK"); return !(e && e[0] == '0'); }();
        static const bool check = std::getenv("GOW_SND_CTRL_CHECK") != nullptr;
        for (Core &c : lane.cores)
            for (uint32_t index = 0; index < VoicesPerCore; ++index)
                if (c.voices[index].active)
                {
                    if (check)
                    {
                        // PC check: the per-sample loop on a copy of the voice / ENDX, then the stretches, compared
                        const Voice before = c.voices[index];
                        const uint32_t endx = c.endx;
                        controlVoice(lane, c, index, samples);
                        const Voice want = c.voices[index];
                        const uint32_t wantEndx = c.endx;
                        c.voices[index] = before;
                        c.endx = endx;
                        controlVoiceBulk(lane, c, index, samples);
                        const Voice &got = c.voices[index];
                        const bool same = got.active == want.active && got.nax == want.nax && got.playBlock == want.playBlock &&
                                          got.playStarted == want.playStarted && got.lsa == want.lsa &&
                                          got.pitchCounter == want.pitchCounter && got.decodedIndex == want.decodedIndex &&
                                          got.blockFlags == want.blockFlags && got.phase == want.phase &&
                                          got.envelope == want.envelope && got.envelopeCounter == want.envelopeCounter &&
                                          c.endx == wantEndx;
                        static uint64_t calls = 0, voiceSamples = 0, bad = 0;
                        ++calls;
                        voiceSamples += samples;
                        if (!same && ++bad <= 20u)
                            std::fprintf(stderr, "[snd-ctrl] mismatch voice %u samples %llu: env %d/%d cnt %u/%u phase %d/%d pc %x/%x di %u/%u nax %x/%x act %d/%d\\n",
                                         index, (unsigned long long)samples, got.envelope, want.envelope, got.envelopeCounter,
                                         want.envelopeCounter, (int)got.phase, (int)want.phase, got.pitchCounter, want.pitchCounter,
                                         got.decodedIndex, want.decodedIndex, got.nax, want.nax, (int)got.active, (int)want.active);
                        if (calls % 200000u == 0u)
                            std::fprintf(stderr, "[snd-ctrl] check calls=%llu voice_samples=%llu mismatches=%llu\\n",
                                         (unsigned long long)calls, (unsigned long long)voiceSamples, (unsigned long long)bad);
                    }
                    else if (bulk)
                        controlVoiceBulk(lane, c, index, samples);
                    else
                        controlVoice(lane, c, index, samples);
                }
        lane.lastCycle += samples * CyclesPerSample;
    }

    uint64_t SoundEngine::envelopeRun(Voice &v, uint64_t samples)
    {
        uint64_t done = 0;
        while (done < samples)
        {
            stepEnvelope(v); // one sample exactly (a tick, a phase change, the check after it)
            ++done;
            if (!v.active)
                return done;
            // the samples after it without a tick only count: the envelope and so the phase checks stay as they are
            // (the parameters cannot change inside one control step: the driver's writes come between them)
            uint32_t rate = 0;
            bool exponential = false, increase = false;
            bool pending = false; // the phase check fires at the next sample without a tick: that one exactly
            switch (v.phase)
            {
            case Voice::Phase::Attack:
                rate = (v.adsr1 >> 8u) & 0x7Fu;
                exponential = (v.adsr1 & 0x8000u) != 0u;
                increase = true;
                pending = v.envelope >= 0x7FFF;
                break;
            case Voice::Phase::Decay:
                rate = ((v.adsr1 >> 4u) & 0xFu) * 4u;
                pending = v.envelope <= static_cast<int32_t>(((v.adsr1 & 0xFu) + 1u) * 0x800u);
                break;
            case Voice::Phase::Sustain:
                rate = (v.adsr2 >> 6u) & 0x7Fu;
                exponential = (v.adsr2 & 0x8000u) != 0u;
                increase = (v.adsr2 & 0x4000u) == 0u;
                break;
            case Voice::Phase::Release:
                rate = (v.adsr2 & 0x1Fu) * 4u;
                pending = v.envelope <= 0;
                break;
            case Voice::Phase::Off:
                return samples; // stepEnvelope does nothing in Off
            }
            if (pending)
                continue;
            const int32_t shiftValue = static_cast<int32_t>(rate >> 2u);
            uint32_t cycles = 1u << static_cast<uint32_t>(std::max(0, shiftValue - 11));
            if (exponential && increase && v.envelope > 0x6000)
                cycles *= 4u;
            if (v.envelopeCounter + 1u < cycles)
            {
                const uint64_t idle = std::min<uint64_t>(cycles - 1u - v.envelopeCounter, samples - done);
                v.envelopeCounter += static_cast<uint32_t>(idle);
                done += idle;
            }
        }
        return done;
    }

    void SoundEngine::controlVoiceBulk(Lane &lane, Core &c, uint32_t index, uint64_t samples)
    {
        Voice &v = c.voices[index];
        const uint32_t pitch = std::min<uint32_t>(v.pitch, 0x3FFFu);
        uint64_t left = samples;
        while (left > 0u)
        {
            // the samples before the next one that decodes a block: their pitch steps only consume decoded samples
            const uint32_t room = v.decodedIndex >= 28u ? 0u : 28u - v.decodedIndex;
            const uint64_t limit = (static_cast<uint64_t>(room) + 1u) * 0x1000u; // pitchCounter stays below it
            uint64_t run = left;
            if (pitch != 0u)
                run = v.pitchCounter >= limit ? 0u : std::min<uint64_t>(left, (limit - 1u - v.pitchCounter) / pitch);
            if (run == 0u)
            {
                // one sample as controlVoice makes it (its pitch step decodes a block)
                v.pitchCounter += pitch;
                while (v.pitchCounter >= 0x1000u)
                {
                    v.pitchCounter -= 0x1000u;
                    if (v.decodedIndex >= 28u)
                    {
                        decodeBlock<false>(lane, c, index);
                        if (!v.active)
                            return;
                    }
                    ++v.decodedIndex;
                }
                stepEnvelope(v);
                if (!v.active)
                    return;
                --left;
                continue;
            }
            // the envelope first (it may end the voice inside the stretch: the pitch steps then go up to that sample)
            const uint64_t ran = envelopeRun(v, run);
            const uint64_t total = v.pitchCounter + ran * pitch;
            v.decodedIndex += static_cast<uint32_t>(total >> 12u);
            v.pitchCounter = static_cast<uint32_t>(total & 0xFFFu);
            if (!v.active)
                return;
            left -= ran;
        }
    }
"""
b = b.replace(old, new)
open(p, 'wb').write(b.encode())
print('patched')
