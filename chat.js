// League chat storage. Messages live beside the room, never inside it, so chatting
// cannot change a draft revision or make someone's pick stale.
export const historyLimit = 200
export const textLimit = 500

// Seat number of a manager who can use this room's chat, or -1. Practice rooms have no chat.
export const chatSeat = (game,key)=>game.solo?-1:game.keys.indexOf(key)

function clean(text) {
  if (typeof text!=='string') throw Error('Enter a message.')
  const plain=text.replace(/\r\n?/g,'\n').replace(/[\0-\x08\x0b-\x1f\x7f]/g,'').toWellFormed().trim()
  if (!/[^\p{C}\p{Z}\s]/u.test(plain)) throw Error('Enter a message.')
  if (plain.length>textLimit) throw Error(`Keep messages to ${textLimit} characters.`)
  return plain
}

export function chatStore(db) {
  db.exec(`CREATE TABLE IF NOT EXISTS chat_messages (
    room TEXT NOT NULL REFERENCES rooms(id) ON DELETE CASCADE, id INTEGER NOT NULL,
    seat INTEGER NOT NULL, nonce TEXT NOT NULL, text TEXT NOT NULL, at INTEGER NOT NULL,
    PRIMARY KEY (room,id), UNIQUE (room,seat,nonce));
    CREATE TRIGGER IF NOT EXISTS trim_chat AFTER INSERT ON chat_messages BEGIN
      DELETE FROM chat_messages WHERE room=NEW.room AND id<=NEW.id-${historyLimit};
    END;`)
  // IDs count up within each room. Pruning keeps the newest rows, so none is reused.
  const insert=db.prepare(`INSERT INTO chat_messages
    SELECT ?1,COALESCE(MAX(id),0)+1,?2,?3,?4,?5 FROM chat_messages WHERE room=?1
    ON CONFLICT (room,seat,nonce) DO NOTHING`)
  const list=db.prepare('SELECT id,seat,text,at FROM chat_messages WHERE room=? AND id>? ORDER BY id')
  return {
    // Resending the same nonce after a lost response does not post twice.
    post(room,seat,{type,text,nonce}) {
      if (type!=='message') throw Error('Unknown chat action.')
      if (typeof nonce!=='string' || !/^[a-f0-9]{32}$/.test(nonce)) throw Error('Invalid message ID.')
      insert.run(room,seat,nonce,clean(text),Date.now())
    },
    since:(room,teams,after=0)=>list.all(room,after).map(m=>({...m,team:teams[m.seat]}))
  }
}
