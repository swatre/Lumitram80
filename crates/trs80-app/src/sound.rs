//! Sortie du son vers la carte audio.

use std::collections::VecDeque;
use std::sync::{Arc, Mutex};

use cpal::traits::{DeviceTrait, HostTrait, StreamTrait};
use cpal::{Device, FromSample, SampleFormat, SizedSample, Stream, StreamConfig};

type Queue = Arc<Mutex<VecDeque<f32>>>;

/// Durées gardées en avance : assez pour une image lente, sans retard audible.
const MIN_QUEUED_MS: usize = 30;
const MAX_QUEUED_MS: usize = 150;

pub struct Speaker {
    rate: u32,
    queue: Queue,
    _stream: Stream,
}

impl Speaker {
    /// Rend `None` si le PC n'a pas de sortie son utilisable.
    pub fn open() -> Option<Self> {
        let device = cpal::default_host().default_output_device()?;
        let supported = device.default_output_config().ok()?;
        let queue = Queue::default();
        let format = supported.sample_format();
        let config: StreamConfig = supported.into();
        let stream = match format {
            SampleFormat::F32 => start::<f32>(&device, config, &queue),
            SampleFormat::I16 => start::<i16>(&device, config, &queue),
            SampleFormat::I32 => start::<i32>(&device, config, &queue),
            SampleFormat::U16 => start::<u16>(&device, config, &queue),
            SampleFormat::U8 => start::<u8>(&device, config, &queue),
            _ => None,
        }?;
        Some(Self {
            rate: config.sample_rate,
            queue,
            _stream: stream,
        })
    }

    pub fn rate(&self) -> u32 {
        self.rate
    }

    /// Ajoute les échantillons d'une image. `None` coupe le son tout de suite.
    pub fn play(&self, samples: Option<&[f32]>) {
        let Ok(mut queue) = self.queue.lock() else {
            return;
        };
        let Some(samples) = samples else {
            queue.clear();
            return;
        };
        let length = |ms: usize| self.rate as usize * ms / 1000;
        if queue.len() + samples.len() <= length(MAX_QUEUED_MS) {
            queue.extend(samples);
        }
        let missing = length(MIN_QUEUED_MS).saturating_sub(queue.len());
        queue.extend(std::iter::repeat_n(0.0, missing));
    }
}

fn start<T>(device: &Device, config: StreamConfig, queue: &Queue) -> Option<Stream>
where
    T: SizedSample + FromSample<f32>,
{
    let queue = Arc::clone(queue);
    let channels = usize::from(config.channels).max(1);
    let stream = device
        .build_output_stream(
            config,
            move |data: &mut [T], _: &cpal::OutputCallbackInfo| {
                let mut queue = queue.lock().ok();
                for frame in data.chunks_mut(channels) {
                    let sample = queue.as_mut().and_then(|q| q.pop_front()).unwrap_or(0.0);
                    frame.fill(T::from_sample(sample));
                }
            },
            |_| {}, // une coupure passagère ne doit pas arrêter le programme
            None,
        )
        .ok()?;
    stream.play().ok()?;
    Some(stream)
}
