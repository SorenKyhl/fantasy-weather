import {draftRoom} from './draft-room.js'

export function practice(main,helpers,{create,move,view}) {
  const form=main.querySelector('form')
  const input=form.elements.team
  input.oninput=()=>input.setCustomValidity('')
  form.onsubmit=e=>{
    e.preventDefault()
    if(!input.value.trim()) {
      input.setCustomValidity('Enter a team name.')
      input.reportValidity()
      return
    }
    const game=create({name:'Practice',team:input.value,size:Number(form.elements.size.value),solo:true},'local')
    const render=draftRoom(main,{...helpers,sync(action){
      move(game,action,'local')
      render(view(game,'local'))
    }})
    render(view(game,'local'))
  }
}
